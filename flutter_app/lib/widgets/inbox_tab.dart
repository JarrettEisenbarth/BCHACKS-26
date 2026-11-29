import 'dart:async';

import 'package:flutter/material.dart';

import '../address_book_store.dart';
import '../mesh_peer_resolver.dart';
import '../message.dart';
import '../message_timestamp_formatter.dart';
import '../messenger_session.dart';
import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';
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

/// Pixel-styled Inbox organizing sketches into 1-on-1 peer chats with
/// Discord-style timestamps, async E2EE decryption, swipe deletion, and replies.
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

  String? get _selectedPeerId => widget.onActiveChatChanged != null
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

  static String _shortId(String id) => id.length <= 8 ? id : id.substring(0, 8);

  static String? _nonEmpty(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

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

  void _closeChat() => _setSelectedPeerId(null);

  List<ChatThread> _buildChatThreads() {
    final myId = widget.session.localUser.id;
    final grouped = <String, List<Message>>{};

    for (final message in widget.session.messages) {
      if (_isDismissed(message)) continue;
      final String? peerId;
      if (message.senderId == myId) {
        final recipient = message.recipientId?.trim();
        if (recipient == null || recipient.isEmpty) continue;
        peerId = recipient;
      } else {
        peerId = message.senderId;
      }
      if (peerId.isEmpty) continue;
      grouped.putIfAbsent(peerId, () => <Message>[]).add(message);
    }

    final threads = <ChatThread>[
      for (final entry in grouped.entries)
        _buildSingleThread(entry.key, entry.value, myId: myId),
    ];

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
      final candidateName = _nonEmpty(msg.senderName);
      if (inlineSenderName == null && candidateName != null) {
        inlineSenderName = candidateName;
      }
      if (_nonEmpty(msg.senderPublicKey) != null) {
        hasInlineSenderKey = true;
      }
    }

    final displayName = _nonEmpty(contact?.nickname) ??
        _nonEmpty(contact?.name) ??
        _nonEmpty(syncedUser?.name) ??
        inlineSenderName ??
        _nonEmpty(nearbyPeer?.name) ??
        'Peer ${_shortId(peerId)}';

    final hasPublicKey = (contact?.hasPublicKey ?? false) ||
        (_nonEmpty(syncedUser?.publicKey) != null) ||
        (_nonEmpty(nearbyPeer?.publicKey) != null) ||
        hasInlineSenderKey;

    final unreadCount =
        chronological.where((m) => m.senderId != myId && !m.seen).length;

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

  String _localAuthorLabel() {
    final myName = widget.session.localUser.user.name.trim();
    return myName.isEmpty ? 'YOU' : '$myName (YOU)';
  }

  Future<void> _openMessageDetail(ChatThread thread, Message message) async {
    final myId = widget.session.localUser.id;
    if (!message.seen && message.senderId != myId && message.id != null) {
      await _markIdsSeen([message.id!]);
    }
    if (!mounted) return;

    final isOutgoing = message.senderId == myId;
    final headerLabel = isOutgoing
        ? '${_localAuthorLabel()} -> ${thread.displayName}'
        : thread.displayName;
    final replyContact = thread.contact;
    final now = _currentNow();
    final discord = MessageTimestampFormatter.formatDiscordTimestamp(
      message.timestamp,
      now: now,
    );
    final actual = MessageTimestampFormatter.formatActualTimestamp(
      message.timestamp,
    );

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final px = PixelScale.of(dialogContext);
        return DefaultTextStyle(
          style: PixelText.body,
          child: Material(
            type: MaterialType.transparency,
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(px(6)),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 420,
                    maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.76,
                  ),
                  child: PixelBox(
                    shadow: 3,
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    headerLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: PixelText.label,
                                  ),
                                  Text(
                                    discord == actual
                                        ? actual
                                        : '$discord · $actual',
                                    style: PixelText.caption,
                                  ),
                                ],
                              ),
                            ),
                            _SecurityModePill(encrypted: message.encrypted),
                            SizedBox(width: px(3)),
                            PixelButton(
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
                              child: const Text('X'),
                            ),
                          ],
                        ),
                        SizedBox(height: px(4)),
                        Expanded(
                          child: _DecryptedDrawingView(
                            session: widget.session,
                            message: message,
                          ),
                        ),
                        if (replyContact != null) ...[
                          SizedBox(height: px(4)),
                          PixelButton(
                            color: PixelPalette.accent,
                            onPressed: () {
                              Navigator.of(dialogContext).pop();
                              widget.onReplyToContact(replyContact);
                            },
                            child: Text(
                              'REPLY TO ${replyContact.displayName.toUpperCase()}',
                              textAlign: TextAlign.center,
                              style: PixelText.label.copyWith(
                                color: PixelPalette.paper,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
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
      return _buildConversationView(context, activeThread, now);
    }

    return _buildChatListView(context, threads, now);
  }

  Widget _buildChatListView(
    BuildContext context,
    List<ChatThread> threads,
    DateTime now,
  ) {
    final px = PixelScale.of(context);
    if (threads.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(px(6)),
          child: const PixelBox(
            shadow: 1,
            padding: EdgeInsets.all(6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('NO CHATS YET', style: PixelText.title),
                SizedBox(height: 6),
                Text(
                  'Send a main unicast sketch to nearby peers or pick a saved contact to start chatting.',
                  textAlign: TextAlign.center,
                  style: PixelText.caption,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(px(4), px(2), px(4), px(2)),
          child: Text(
            'Direct Chats (${threads.length})',
            style: PixelText.label.copyWith(color: PixelPalette.muted),
          ),
        ),
        Expanded(
          child: ListView.separated(
            key: const Key('chat_threads_list'),
            padding: EdgeInsets.fromLTRB(px(4), 0, px(4), px(6)),
            itemCount: threads.length,
            separatorBuilder: (_, __) => SizedBox(height: px(3)),
            itemBuilder: (context, index) =>
                _buildChatThreadTile(context, threads[index], now),
          ),
        ),
      ],
    );
  }

  Widget _buildChatThreadTile(
    BuildContext context,
    ChatThread thread,
    DateTime now,
  ) {
    final px = PixelScale.of(context);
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
      snippet =
          latest.encrypted ? 'You: encrypted sketch' : 'You: nearby sketch';
    } else {
      snippet = latest.encrypted ? 'Encrypted sketch' : 'Nearby intro sketch';
    }

    return GestureDetector(
      key: Key('chat_thread_${thread.peerId}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _openChat(thread),
      child: PixelBox(
        shadow: 2,
        borderColor: hasUnread ? PixelPalette.accent : PixelPalette.outline,
        border: hasUnread ? 2 : 1,
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            _PixelPeerAvatar(
              label: thread.displayName,
              isNearby: thread.nearbyPeer != null,
            ),
            SizedBox(width: px(3)),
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
                          style: PixelText.label,
                        ),
                      ),
                      if (timestampLabel.isNotEmpty) ...[
                        SizedBox(width: px(2)),
                        Text(
                          timestampLabel,
                          key: Key('chat_timestamp_${thread.peerId}'),
                          style: PixelText.caption.copyWith(
                            color: hasUnread
                                ? PixelPalette.accent
                                : PixelPalette.muted,
                            fontWeight: hasUnread ? FontWeight.w700 : null,
                          ),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: px(2)),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          snippet,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: PixelText.caption.copyWith(
                            color: hasUnread
                                ? PixelPalette.ink
                                : PixelPalette.muted,
                          ),
                        ),
                      ),
                      if (hasUnread) ...[
                        SizedBox(width: px(2)),
                        PixelBox(
                          key: Key('chat_unread_${thread.peerId}'),
                          shadow: 0,
                          cornerSteps: 0,
                          color: PixelPalette.accent,
                          borderColor: PixelPalette.accent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 1,
                          ),
                          child: Text(
                            '${thread.unreadCount}',
                            style: PixelText.caption.copyWith(
                              color: PixelPalette.paper,
                              fontWeight: FontWeight.w700,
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
              SizedBox(width: px(3)),
              SizedBox(
                width: 44,
                height: 44,
                child: _DecryptedDrawingView(
                  session: widget.session,
                  message: latest,
                  compactError: true,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildConversationView(
    BuildContext context,
    ChatThread thread,
    DateTime now,
  ) {
    final px = PixelScale.of(context);
    final statusParts = <String>[
      thread.hasPublicKey ? 'E2EE' : 'MESH',
      if (thread.nearbyPeer != null) thread.nearbyPeer!.hopBadgeLabel,
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeChat();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(px(3), px(1), px(3), px(2)),
            child: PixelBox(
              shadow: 1,
              padding: const EdgeInsets.all(3),
              child: Row(
                children: [
                  PixelButton(
                    key: const Key('chat_back_button'),
                    onPressed: _closeChat,
                    child: const Text('<'),
                  ),
                  SizedBox(width: px(3)),
                  _PixelPeerAvatar(
                    label: thread.displayName,
                    isNearby: thread.nearbyPeer != null,
                  ),
                  SizedBox(width: px(3)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          thread.displayName,
                          key: Key('chat_header_title_${thread.peerId}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: PixelText.label,
                        ),
                        Text(
                          statusParts.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: PixelText.caption,
                        ),
                      ],
                    ),
                  ),
                  if (thread.contact != null)
                    PixelButton(
                      key: Key('chat_reply_button_${thread.peerId}'),
                      color: PixelPalette.accent,
                      onPressed: () => widget.onReplyToContact(thread.contact!),
                      child: Text(
                        'DRAW',
                        style: PixelText.label.copyWith(
                          color: PixelPalette.paper,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: thread.messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(px(6)),
                      child: Text(
                        'No sketches in your chat with ${thread.displayName} yet.',
                        textAlign: TextAlign.center,
                        style: PixelText.caption,
                      ),
                    ),
                  )
                : ListView.builder(
                    key: Key('chat_messages_list_${thread.peerId}'),
                    reverse: true,
                    padding: EdgeInsets.symmetric(
                      horizontal: px(3),
                      vertical: px(3),
                    ),
                    itemCount: thread.messages.length,
                    itemBuilder: (context, index) {
                      final chronoIndex = thread.messages.length - 1 - index;
                      final message = thread.messages[chronoIndex];
                      final previous = chronoIndex > 0
                          ? thread.messages[chronoIndex - 1]
                          : null;
                      final showDate = previous == null ||
                          !MessageTimestampFormatter.isSameLocalDay(
                            previous.timestamp,
                            message.timestamp,
                          );

                      return Padding(
                        padding: EdgeInsets.only(bottom: px(3)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (showDate)
                              _DateDivider(
                                label:
                                    MessageTimestampFormatter.formatDateDivider(
                                  message.timestamp,
                                ),
                              ),
                            _buildChatMessageItem(
                                context, thread, message, now),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          if (thread.contact != null)
            Padding(
              padding: EdgeInsets.fromLTRB(px(3), 0, px(3), px(3)),
              child: GestureDetector(
                key: Key('chat_compose_${thread.peerId}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onReplyToContact(thread.contact!),
                child: PixelBox(
                  shadow: 1,
                  color: PixelPalette.surface,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'SKETCH TO ${thread.displayName.toUpperCase()}...',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: PixelText.label,
                        ),
                      ),
                      const _SecurityModePill(encrypted: true),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildChatMessageItem(
    BuildContext context,
    ChatThread thread,
    Message message,
    DateTime now,
  ) {
    final px = PixelScale.of(context);
    final myId = widget.session.localUser.id;
    final isOutgoing = message.senderId == myId;
    final authorLabel = isOutgoing ? _localAuthorLabel() : thread.displayName;
    final cardId = message.id ??
        '${message.senderId}-${message.timestamp.microsecondsSinceEpoch}';
    final timestampLabel = MessageTimestampFormatter.formatDiscordTimestamp(
      message.timestamp,
      now: now,
    );
    final replyContact = !isOutgoing ? thread.contact : null;

    final card = Align(
      alignment: isOutgoing ? Alignment.centerRight : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: 0.92,
        child: GestureDetector(
          key: Key('message_card_$cardId'),
          behavior: HitTestBehavior.opaque,
          onTap: () => _openMessageDetail(thread, message),
          child: PixelBox(
            shadow: 2,
            color: isOutgoing ? PixelPalette.surface : PixelPalette.panel,
            borderColor:
                isOutgoing ? PixelPalette.accent : PixelPalette.outline,
            padding: const EdgeInsets.all(4),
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
                        style: PixelText.label.copyWith(
                          color: isOutgoing
                              ? PixelPalette.accent
                              : PixelPalette.ink,
                        ),
                      ),
                    ),
                    SizedBox(width: px(2)),
                    Text(
                      timestampLabel,
                      key: Key('message_timestamp_$cardId'),
                      style: PixelText.caption,
                    ),
                    const Spacer(),
                    SizedBox(width: px(2)),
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
                SizedBox(height: px(3)),
                SizedBox(
                  height: 152,
                  child: _DecryptedDrawingView(
                    session: widget.session,
                    message: message,
                  ),
                ),
                if (replyContact != null) ...[
                  SizedBox(height: px(3)),
                  Align(
                    alignment: Alignment.centerRight,
                    child: PixelButton(
                      key: Key('reply_message_$cardId'),
                      onPressed: () => widget.onReplyToContact(replyContact),
                      child: Text(
                          'REPLY TO ${replyContact.displayName.toUpperCase()}'),
                    ),
                  ),
                ],
              ],
            ),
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
    return PixelBox(
      shadow: 0,
      color: PixelPalette.danger,
      borderColor: PixelPalette.danger,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Align(
        alignment: alignment,
        child: Text(
          'DELETE',
          style: PixelText.label.copyWith(color: PixelPalette.paper),
        ),
      ),
    );
  }
}

class _PixelPeerAvatar extends StatelessWidget {
  final String label;
  final bool isNearby;

  const _PixelPeerAvatar({
    required this.label,
    required this.isNearby,
  });

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    final initial = label.trim().isEmpty
        ? '?'
        : label.trim().characters.first.toUpperCase();

    return Stack(
      clipBehavior: Clip.none,
      children: [
        PixelBox(
          shadow: 0,
          cornerSteps: 0,
          color: PixelPalette.surface,
          padding: EdgeInsets.zero,
          child: SizedBox.square(
            dimension: px(16),
            child: Center(
              child: Text(
                initial,
                style: PixelText.label.copyWith(color: PixelPalette.accent),
              ),
            ),
          ),
        ),
        if (isNearby)
          Positioned(
            right: -px(1),
            bottom: -px(1),
            child: ColoredBox(
              color: PixelPalette.success,
              child: SizedBox.square(dimension: px(5)),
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
    final px = PixelScale.of(context);
    return Padding(
      padding: EdgeInsets.only(top: px(1), bottom: px(3)),
      child: Center(
        child: PixelBox(
          shadow: 0,
          cornerSteps: 0,
          color: PixelPalette.surface,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          child: Text(label.toUpperCase(), style: PixelText.caption),
        ),
      ),
    );
  }
}

class _SecurityModePill extends StatelessWidget {
  final bool encrypted;

  const _SecurityModePill({super.key, required this.encrypted});

  @override
  Widget build(BuildContext context) {
    final color = encrypted ? PixelPalette.success : PixelPalette.muted;
    return PixelBox(
      shadow: 0,
      cornerSteps: 0,
      borderColor: color,
      color: PixelPalette.paper,
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
      child: Text(
        encrypted ? 'E2EE' : 'MESH',
        style: PixelText.caption.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 10,
        ),
      ),
    );
  }
}

class _DecryptedDrawingView extends StatelessWidget {
  final MessengerSession session;
  final Message message;
  final bool compactError;

  const _DecryptedDrawingView({
    required this.session,
    required this.message,
    this.compactError = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!message.encrypted) {
      return DrawingPreview(rawDrawing: message.drawing);
    }

    return FutureBuilder<Object>(
      future: session.resolveDrawingPayload(message),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return PixelBox(
            shadow: 0,
            cornerSteps: 0,
            borderColor: PixelPalette.danger,
            color: PixelPalette.paper,
            padding: EdgeInsets.all(compactError ? 2 : 5),
            child: Center(
              child: Text(
                compactError
                    ? 'ERR'
                    : 'Could not decrypt sketch for this device',
                textAlign: TextAlign.center,
                style: PixelText.caption.copyWith(
                  color: PixelPalette.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          );
        }

        if (!snapshot.hasData) {
          return const PixelBox(
            shadow: 0,
            cornerSteps: 0,
            color: PixelPalette.surface,
            child: Center(child: Text('...', style: PixelText.caption)),
          );
        }

        return DrawingPreview(rawDrawing: snapshot.data);
      },
    );
  }
}
