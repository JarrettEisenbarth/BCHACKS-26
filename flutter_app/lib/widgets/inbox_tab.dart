import 'dart:async';

import 'package:flutter/material.dart';

import '../address_book_store.dart';
import '../mesh_peer_resolver.dart';
import '../message.dart';
import '../message_timestamp_formatter.dart';
import '../messenger_session.dart';
import 'drawing_preview.dart';

/// Summary and chronological message history for an individual 1-on-1 peer chat.
class ChatThread {
  final String peerId;
  final String displayName;
  final ContactEntry? contact;
  final DiscoveredMeshPeer? nearbyPeer;
  final bool hasPublicKey;
  final List<Message> messages;
  final int unreadCount;

  const ChatThread({
    required this.peerId,
    required this.displayName,
    required this.contact,
    required this.nearbyPeer,
    required this.hasPublicKey,
    required this.messages,
    required this.unreadCount,
  });

  Message? get latestMessage => messages.isEmpty ? null : messages.last;
}

/// Inbox tab organizing sketches into individual 1-on-1 user chats rather than
/// a single mixed feed, with Discord-style timestamps (`Just now` -> `2 mins ago`
/// -> `1 day ago` -> actual timestamp), async E2EE decryption, swipe deletion,
/// and one-tap sketch replies.
class InboxTab extends StatefulWidget {
  final MessengerSession session;
  final Set<String> dismissedIds;
  final Set<String> dismissedBatchIds;
  final ValueChanged<Message> onDismissMessage;
  final ValueChanged<ContactEntry> onReplyToContact;
  final bool isActiveTab;
  final String? activeChatPeerId;
  final ValueChanged<String?>? onActiveChatChanged;
  final DateTime Function()? nowProvider;

  const InboxTab({
    super.key,
    required this.session,
    required this.dismissedIds,
    required this.dismissedBatchIds,
    required this.onDismissMessage,
    required this.onReplyToContact,
    this.isActiveTab = true,
    this.activeChatPeerId,
    this.onActiveChatChanged,
    this.nowProvider,
  });

  @override
  State<InboxTab> createState() => _InboxTabState();
}

class _InboxTabState extends State<InboxTab> {
  String? _internalSelectedPeerId;
  Timer? _timestampRefreshTimer;
  final Set<String> _markingSeenIds = <String>{};

  String? get _selectedPeerId =>
      widget.onActiveChatChanged != null
          ? widget.activeChatPeerId
          : _internalSelectedPeerId;

  void _setSelectedPeerId(String? peerId) {
    if (widget.onActiveChatChanged != null) {
      widget.onActiveChatChanged!(peerId);
    } else {
      setState(() => _internalSelectedPeerId = peerId);
    }
  }

  DateTime _currentNow() => (widget.nowProvider ?? DateTime.now)();

  bool _isDismissed(Message m) =>
      (m.id != null && widget.dismissedIds.contains(m.id)) ||
      (m.batchId != null && widget.dismissedBatchIds.contains(m.batchId));

  static String _shortId(String id) =>
      id.length <= 8 ? id : id.substring(0, 8);

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSessionUpdated);
    _scheduleTimestampRefresh();
    _scheduleMarkActiveChatSeen();
  }

  @override
  void didUpdateWidget(covariant InboxTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_onSessionUpdated);
      widget.session.addListener(_onSessionUpdated);
    }
    _scheduleTimestampRefresh();
    if ((widget.isActiveTab && !oldWidget.isActiveTab) ||
        widget.activeChatPeerId != oldWidget.activeChatPeerId) {
      _scheduleMarkActiveChatSeen();
    }
  }

  @override
  void dispose() {
    _timestampRefreshTimer?.cancel();
    widget.session.removeListener(_onSessionUpdated);
    super.dispose();
  }

  void _onSessionUpdated() {
    _scheduleTimestampRefresh();
    _scheduleMarkActiveChatSeen();
  }

  void _scheduleTimestampRefresh() {
    _timestampRefreshTimer?.cancel();
    _timestampRefreshTimer = null;
    if (widget.nowProvider != null) return;

    final myId = widget.session.localUser.id;
    final timestamps = widget.session.messages
        .where((m) => !_isDismissed(m))
        .where(
          (m) =>
              m.senderId != myId ||
              (m.recipientId != null && m.recipientId!.isNotEmpty),
        )
        .map((m) => m.timestamp);

    final delay = MessageTimestampFormatter.nextRefreshDelay(timestamps);
    if (delay == null) return;

    _timestampRefreshTimer = Timer(delay, () {
      if (!mounted) return;
      setState(() {});
      _scheduleTimestampRefresh();
    });
  }

  void _scheduleMarkActiveChatSeen() {
    final openPeerId = _selectedPeerId;
    if (!widget.isActiveTab || openPeerId == null) return;

    final myId = widget.session.localUser.id;
    final unseenIds = widget.session.messages
        .where(
          (m) =>
              !_isDismissed(m) &&
              !m.seen &&
              m.senderId == openPeerId &&
              m.senderId != myId &&
              m.id != null &&
              !_markingSeenIds.contains(m.id),
        )
        .map((m) => m.id!)
        .toList();

    if (unseenIds.isEmpty) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.isActiveTab || _selectedPeerId != openPeerId) {
        return;
      }
      _markIdsSeen(unseenIds);
    });
  }

  Future<void> _markIdsSeen(Iterable<String> messageIds) async {
    for (final id in messageIds) {
      if (!_markingSeenIds.add(id)) continue;
      try {
        await widget.session.markMessageSeen(id);
      } finally {
        _markingSeenIds.remove(id);
      }
    }
  }

  void _openChat(ChatThread thread) {
    _setSelectedPeerId(thread.peerId);
    final myId = widget.session.localUser.id;
    final unseenIds = thread.messages
        .where((m) => !m.seen && m.senderId != myId && m.id != null)
        .map((m) => m.id!)
        .toList();
    if (unseenIds.isNotEmpty) {
      unawaited(_markIdsSeen(unseenIds));
    }
  }

  void _closeChat() {
    _setSelectedPeerId(null);
  }

  List<ChatThread> _buildChatThreads() {
    final myId = widget.session.localUser.id;
    final grouped = <String, List<Message>>{};

    for (final message in widget.session.messages) {
      if (_isDismissed(message)) continue;
      final String? peerId;
      if (message.senderId == myId) {
        final recipient = message.recipientId?.trim();
        if (recipient == null || recipient.isEmpty) {
          // Local user's unaddressed active broadcast intro (managed on Draw tab).
          continue;
        }
        peerId = recipient;
      } else {
        peerId = message.senderId;
      }
      if (peerId.isEmpty) continue;
      grouped.putIfAbsent(peerId, () => <Message>[]).add(message);
    }

    final threads = <ChatThread>[];
    for (final entry in grouped.entries) {
      threads.add(_buildSingleThread(entry.key, entry.value, myId: myId));
    }

    threads.sort((a, b) {
      final ta = a.latestMessage?.timestamp;
      final tb = b.latestMessage?.timestamp;
      if (ta != null && tb != null) {
        final cmp = tb.compareTo(ta);
        if (cmp != 0) return cmp;
      } else if (tb != null) {
        return 1;
      } else if (ta != null) {
        return -1;
      }
      return a.peerId.compareTo(b.peerId);
    });

    return threads;
  }

  ChatThread _buildSingleThread(
    String peerId,
    List<Message> rawMessages, {
    required String myId,
  }) {
    final chronological = List<Message>.of(rawMessages)
      ..sort((a, b) {
        final cmp = a.timestamp.compareTo(b.timestamp);
        if (cmp != 0) return cmp;
        return (a.id ?? '').compareTo(b.id ?? '');
      });

    final contact = widget.session.getContact(peerId);
    final syncedUser = widget.session.usersById[peerId];
    DiscoveredMeshPeer? nearbyPeer;
    for (final candidate in widget.session.nearbyPeers) {
      if (candidate.userId == peerId) {
        nearbyPeer = candidate;
        break;
      }
    }

    String? inlineSenderName;
    var hasInlineSenderKey = false;
    for (var i = chronological.length - 1; i >= 0; i--) {
      final msg = chronological[i];
      if (msg.senderId != peerId) continue;
      final candidateName = msg.senderName?.trim();
      if (inlineSenderName == null &&
          candidateName != null &&
          candidateName.isNotEmpty) {
        inlineSenderName = candidateName;
      }
      final candidateKey = msg.senderPublicKey?.trim();
      if (candidateKey != null && candidateKey.isNotEmpty) {
        hasInlineSenderKey = true;
      }
    }

    final displayName =
        _nonEmpty(contact?.nickname) ??
        _nonEmpty(contact?.name) ??
        _nonEmpty(syncedUser?.name) ??
        inlineSenderName ??
        _nonEmpty(nearbyPeer?.name) ??
        'Peer ${_shortId(peerId)}';

    final hasPublicKey =
        (contact?.hasPublicKey ?? false) ||
        (_nonEmpty(syncedUser?.publicKey) != null) ||
        (_nonEmpty(nearbyPeer?.publicKey) != null) ||
        hasInlineSenderKey;

    final unreadCount = chronological
        .where((m) => m.senderId != myId && !m.seen)
        .length;

    return ChatThread(
      peerId: peerId,
      displayName: displayName,
      contact: contact,
      nearbyPeer: nearbyPeer,
      hasPublicKey: hasPublicKey,
      messages: List.unmodifiable(chronological),
      unreadCount: unreadCount,
    );
  }

  static String? _nonEmpty(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String _localAuthorLabel() {
    final myName = widget.session.localUser.user.name.trim();
    return myName.isEmpty ? 'You' : '$myName (You)';
  }

  String _formatDetailTimestamp(DateTime timestamp, DateTime now) {
    final discord = MessageTimestampFormatter.formatDiscordTimestamp(
      timestamp,
      now: now,
    );
    final actual = MessageTimestampFormatter.formatActualTimestamp(timestamp);
    return discord == actual ? actual : '$discord · $actual';
  }

  Future<void> _openMessageDetail(ChatThread thread, Message message) async {
    final myId = widget.session.localUser.id;
    if (!message.seen && message.senderId != myId && message.id != null) {
      await _markIdsSeen([message.id!]);
    }
    if (!mounted) return;

    final isOutgoing = message.senderId == myId;
    final headerLabel = isOutgoing
        ? '${_localAuthorLabel()} → ${thread.displayName}'
        : thread.displayName;
    final replyContact = thread.contact;
    final now = _currentNow();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * 0.68,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    headerLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _SecurityModePill(encrypted: message.encrypted),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _formatDetailTimestamp(message.timestamp, now),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (replyContact != null)
                        TextButton.icon(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            widget.onReplyToContact(replyContact);
                          },
                          icon: const Icon(Icons.reply_rounded, size: 18),
                          label: const Text('Reply'),
                        ),
                      IconButton(
                        tooltip: 'Close preview',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _DecryptedDrawingView(
                      session: widget.session,
                      message: message,
                      borderRadius: 16,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = _currentNow();
    final threads = _buildChatThreads();
    final openPeerId = _selectedPeerId;

    if (openPeerId != null) {
      ChatThread? activeThread;
      for (final thread in threads) {
        if (thread.peerId == openPeerId) {
          activeThread = thread;
          break;
        }
      }
      activeThread ??= _buildSingleThread(
        openPeerId,
        const [],
        myId: widget.session.localUser.id,
      );
      return _buildConversationView(activeThread, now);
    }

    return _buildChatListView(threads, now);
  }

  Widget _buildChatListView(List<ChatThread> threads, DateTime now) {
    if (threads.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.forum_outlined,
                size: 40,
                color: Color(0xFF64748B),
              ),
              SizedBox(height: 10),
              Text(
                'No chats yet',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Set your main unicast introduction for nearby peers or pick a saved contact to start an individual sketch chat.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            'Direct Chats (${threads.length})',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
              color: Color(0xFF64748B),
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            key: const Key('chat_threads_list'),
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
            itemCount: threads.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) =>
                _buildChatThreadTile(threads[index], now),
          ),
        ),
      ],
    );
  }

  Widget _buildChatThreadTile(ChatThread thread, DateTime now) {
    final myId = widget.session.localUser.id;
    final latest = thread.latestMessage;
    final hasUnread = thread.unreadCount > 0;
    final isLatestOutgoing = latest != null && latest.senderId == myId;
    final timestampLabel = latest != null
        ? MessageTimestampFormatter.formatDiscordTimestamp(
            latest.timestamp,
            now: now,
          )
        : '';

    final String snippet;
    if (latest == null) {
      snippet = 'No sketches yet';
    } else if (isLatestOutgoing) {
      snippet = latest.encrypted
          ? 'You sent an encrypted sketch'
          : 'You sent a nearby sketch';
    } else {
      snippet = latest.encrypted
          ? 'Sent an encrypted sketch'
          : 'Sent a nearby intro sketch';
    }

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: hasUnread ? const Color(0xFF1D4ED8) : const Color(0xFFCBD5E1),
          width: hasUnread ? 1.5 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('chat_thread_${thread.peerId}'),
        onTap: () => _openChat(thread),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              _PeerAvatar(
                label: thread.displayName,
                isNearby: thread.nearbyPeer != null,
                radius: 21,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            thread.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: hasUnread
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        if (timestampLabel.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text(
                            timestampLabel,
                            key: Key('chat_timestamp_${thread.peerId}'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: hasUnread
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: hasUnread
                                  ? const Color(0xFF1D4ED8)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (latest != null) ...[
                          Icon(
                            latest.encrypted
                                ? Icons.lock_rounded
                                : Icons.wifi_tethering_rounded,
                            size: 13,
                            color: latest.encrypted
                                ? const Color(0xFF059669)
                                : const Color(0xFF64748B),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            snippet,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: hasUnread
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: hasUnread
                                  ? const Color(0xFF0F172A)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ),
                        if (hasUnread) ...[
                          const SizedBox(width: 6),
                          Container(
                            key: Key('chat_unread_${thread.peerId}'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1D4ED8),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${thread.unreadCount}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (latest != null) ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: 46,
                  height: 46,
                  child: _DecryptedDrawingView(
                    session: widget.session,
                    message: latest,
                    borderRadius: 8,
                    compactError: true,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConversationView(ChatThread thread, DateTime now) {
    final statusParts = <String>[
      thread.hasPublicKey ? 'End-to-end encrypted' : 'Nearby mesh peer',
      if (thread.nearbyPeer != null) thread.nearbyPeer!.hopBadgeLabel,
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _closeChat();
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(6, 4, 14, 8),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                bottom: BorderSide(color: Color(0xFFCBD5E1)),
              ),
            ),
            child: Row(
              children: [
                IconButton(
                  key: const Key('chat_back_button'),
                  tooltip: 'All chats',
                  onPressed: _closeChat,
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Color(0xFF0F172A),
                  ),
                ),
                _PeerAvatar(
                  label: thread.displayName,
                  isNearby: thread.nearbyPeer != null,
                  radius: 17,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        thread.displayName,
                        key: Key('chat_header_title_${thread.peerId}'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      Row(
                        children: [
                          Icon(
                            thread.hasPublicKey
                                ? Icons.lock_rounded
                                : Icons.wifi_tethering_rounded,
                            size: 11.5,
                            color: thread.hasPublicKey
                                ? const Color(0xFF059669)
                                : const Color(0xFF64748B),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              statusParts.join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (thread.contact != null)
                  FilledButton.tonalIcon(
                    key: Key('chat_reply_button_${thread.peerId}'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    onPressed: () => widget.onReplyToContact(thread.contact!),
                    icon: const Icon(Icons.brush_rounded, size: 16),
                    label: const Text('Draw'),
                  ),
              ],
            ),
          ),
          Expanded(
            child: thread.messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        'No sketches in your chat with ${thread.displayName} yet.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    key: Key('chat_messages_list_${thread.peerId}'),
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    itemCount: thread.messages.length,
                    itemBuilder: (context, index) {
                      final chronologicalIndex =
                          thread.messages.length - 1 - index;
                      final message = thread.messages[chronologicalIndex];
                      final previous = chronologicalIndex > 0
                          ? thread.messages[chronologicalIndex - 1]
                          : null;
                      final showDateDivider =
                          previous == null ||
                          !MessageTimestampFormatter.isSameLocalDay(
                            previous.timestamp,
                            message.timestamp,
                          );

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (showDateDivider)
                              _DateDivider(
                                label:
                                    MessageTimestampFormatter.formatDateDivider(
                                      message.timestamp,
                                    ),
                              ),
                            _buildChatMessageItem(thread, message, now),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          if (thread.contact != null)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: Color(0xFFCBD5E1)),
                ),
              ),
              child: Material(
                color: const Color(0xFFEEF2F6),
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: Key('chat_compose_${thread.peerId}'),
                  onTap: () => widget.onReplyToContact(thread.contact!),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.gesture_rounded,
                          size: 18,
                          color: Color(0xFF1D4ED8),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Sketch a message to ${thread.displayName}...',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.lock_rounded,
                          size: 15,
                          color: Color(0xFF059669),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildChatMessageItem(
    ChatThread thread,
    Message message,
    DateTime now,
  ) {
    final myId = widget.session.localUser.id;
    final isOutgoing = message.senderId == myId;
    final authorLabel = isOutgoing ? _localAuthorLabel() : thread.displayName;
    final cardId =
        message.id ??
        '${message.senderId}-${message.timestamp.microsecondsSinceEpoch}';
    final timestampLabel = MessageTimestampFormatter.formatDiscordTimestamp(
      message.timestamp,
      now: now,
    );
    final replyContact = !isOutgoing ? thread.contact : null;

    final card = Material(
      color: isOutgoing ? const Color(0xFFF8FAFC) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isOutgoing
              ? const Color(0xFF1D4ED8).withValues(alpha: 0.25)
              : const Color(0xFFCBD5E1),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('message_card_$cardId'),
        onTap: () => _openMessageDetail(thread, message),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: isOutgoing
                    ? const Color(0xFF1D4ED8).withValues(alpha: 0.14)
                    : const Color(0xFF059669).withValues(alpha: 0.14),
                child: Text(
                  authorLabel.characters.first.toUpperCase(),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isOutgoing
                        ? const Color(0xFF1D4ED8)
                        : const Color(0xFF059669),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            authorLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: isOutgoing
                                  ? const Color(0xFF1D4ED8)
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          timestampLabel,
                          key: Key('message_timestamp_$cardId'),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const Spacer(),
                        const SizedBox(width: 6),
                        _SecurityModePill(
                          key: Key(
                            message.encrypted
                                ? 'badge_encrypted_$cardId'
                                : 'badge_nearby_$cardId',
                          ),
                          encrypted: message.encrypted,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 160,
                      child: _DecryptedDrawingView(
                        session: widget.session,
                        message: message,
                        borderRadius: 10,
                      ),
                    ),
                    if (replyContact != null) ...[
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          key: Key('reply_message_$cardId'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                          ),
                          onPressed: () =>
                              widget.onReplyToContact(replyContact),
                          icon: const Icon(Icons.reply_rounded, size: 15),
                          label: Text(
                            'Reply to ${replyContact.displayName}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (message.id == null) return card;

    return Dismissible(
      key: Key('dismiss_message_${message.id}'),
      background: _buildDeleteBackground(Alignment.centerLeft),
      secondaryBackground: _buildDeleteBackground(Alignment.centerRight),
      onDismissed: (_) => widget.onDismissMessage(message),
      child: card,
    );
  }

  Widget _buildDeleteBackground(Alignment alignment) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: const Color(0xFFE11D48),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
    );
  }
}

class _PeerAvatar extends StatelessWidget {
  final String label;
  final bool isNearby;
  final double radius;

  const _PeerAvatar({
    required this.label,
    required this.isNearby,
    required this.radius,
  });

  @override
  Widget build(BuildContext context) {
    final initial = label.trim().isEmpty
        ? '?'
        : label.trim().characters.first.toUpperCase();

    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          radius: radius,
          backgroundColor: const Color(0xFF1D4ED8).withValues(alpha: 0.12),
          child: Text(
            initial,
            style: TextStyle(
              fontSize: radius * 0.68,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1D4ED8),
            ),
          ),
        ),
        if (isNearby)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                color: const Color(0xFF059669),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}

class _DateDivider extends StatelessWidget {
  final String label;

  const _DateDivider({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 10),
      child: Row(
        children: [
          const Expanded(child: Divider(color: Color(0xFFCBD5E1), height: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF64748B),
              ),
            ),
          ),
          const Expanded(child: Divider(color: Color(0xFFCBD5E1), height: 1)),
        ],
      ),
    );
  }
}

class _SecurityModePill extends StatelessWidget {
  final bool encrypted;

  const _SecurityModePill({super.key, required this.encrypted});

  @override
  Widget build(BuildContext context) {
    final fg = encrypted ? const Color(0xFF059669) : const Color(0xFF475569);
    final bg = encrypted
        ? const Color(0xFF059669).withValues(alpha: 0.12)
        : const Color(0xFF64748B).withValues(alpha: 0.10);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            encrypted ? Icons.lock_rounded : Icons.wifi_tethering_rounded,
            size: 11,
            color: fg,
          ),
          const SizedBox(width: 4),
          Text(
            encrypted ? 'Encrypted' : 'Nearby',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _DecryptedDrawingView extends StatelessWidget {
  final MessengerSession session;
  final Message message;
  final double borderRadius;
  final bool compactError;

  const _DecryptedDrawingView({
    required this.session,
    required this.message,
    required this.borderRadius,
    this.compactError = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!message.encrypted) {
      return DrawingPreview(
        rawDrawing: message.drawing,
        borderRadius: borderRadius,
      );
    }

    return FutureBuilder<Object>(
      future: session.resolveDrawingPayload(message),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: const Color(0xFFE11D48).withValues(alpha: 0.35),
              ),
            ),
            alignment: Alignment.center,
            padding: EdgeInsets.all(compactError ? 4 : 12),
            child: compactError
                ? const Icon(
                    Icons.gpp_bad_outlined,
                    size: 18,
                    color: Color(0xFFE11D48),
                  )
                : const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.gpp_bad_outlined,
                        size: 18,
                        color: Color(0xFFE11D48),
                      ),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Could not decrypt sketch for this device',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF9F1239),
                          ),
                        ),
                      ),
                    ],
                  ),
          );
        }

        if (!snapshot.hasData) {
          return Container(
            decoration: BoxDecoration(
              color: const Color(0xFFEEF2F6),
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            alignment: Alignment.center,
            child: SizedBox(
              width: compactError ? 16 : 22,
              height: compactError ? 16 : 22,
              child: const CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }

        return DrawingPreview(
          rawDrawing: snapshot.data,
          borderRadius: borderRadius,
        );
      },
    );
  }
}
