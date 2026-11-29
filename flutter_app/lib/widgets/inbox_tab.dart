import 'dart:async';

import 'package:flutter/material.dart';

import '../address_book_store.dart';
import '../message.dart';
import '../message_timestamp_formatter.dart';
import '../messenger_scope.dart';
import '../messenger_session.dart';
import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';
import 'drawing_preview.dart';

export '../messenger_scope.dart' show ChatThread;

/// Pixel-styled Inbox organizing sketches into 1-on-1 peer chats with
/// Discord-style timestamps, async E2EE decryption, swipe deletion, and replies.
class InboxTab extends StatefulWidget {
  final bool isActiveTab;
  final ValueChanged<ContactEntry>? onReply;
  final DateTime Function()? nowProvider;

  const InboxTab({
    super.key,
    this.isActiveTab = true,
    this.onReply,
    this.nowProvider,
  });

  @override
  State<InboxTab> createState() => _InboxTabState();
}

class _InboxTabState extends State<InboxTab> {
  Timer? _timestampRefreshTimer;
  final Set<String> _markingSeenIds = <String>{};
  MessengerController? _boundCtrl;

  DateTime _currentNow() => (widget.nowProvider ?? DateTime.now)();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ctrl = MessengerScope.of(context);
    if (_boundCtrl != ctrl) {
      _boundCtrl?.removeListener(_onControllerUpdated);
      _boundCtrl = ctrl..addListener(_onControllerUpdated);
    }
    _scheduleTimestampRefresh();
    _scheduleMarkActiveChatSeen();
  }

  @override
  void didUpdateWidget(covariant InboxTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleTimestampRefresh();
    if (widget.isActiveTab && !oldWidget.isActiveTab) {
      _scheduleMarkActiveChatSeen();
    }
  }

  @override
  void dispose() {
    _timestampRefreshTimer?.cancel();
    _boundCtrl?.removeListener(_onControllerUpdated);
    super.dispose();
  }

  void _onControllerUpdated() {
    _scheduleTimestampRefresh();
    _scheduleMarkActiveChatSeen();
  }

  void _scheduleTimestampRefresh() {
    _timestampRefreshTimer?.cancel();
    _timestampRefreshTimer = null;
    final ctrl = _boundCtrl;
    if (ctrl == null || widget.nowProvider != null) return;

    final myId = ctrl.session.localUser.id;
    final timestamps = ctrl.session.messages
        .where((m) => !ctrl.isDismissed(m))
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
    final ctrl = _boundCtrl;
    final openPeerId = ctrl?.activeChatPeerId;
    if (ctrl == null || !widget.isActiveTab || openPeerId == null) return;

    final myId = ctrl.session.localUser.id;
    final unseenIds = ctrl.session.messages
        .where(
          (m) =>
              !ctrl.isDismissed(m) &&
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
      if (!mounted ||
          !widget.isActiveTab ||
          _boundCtrl?.activeChatPeerId != openPeerId) {
        return;
      }
      _markIdsSeen(ctrl.session, unseenIds);
    });
  }

  Future<void> _markIdsSeen(
    MessengerSession session,
    Iterable<String> messageIds,
  ) async {
    for (final id in messageIds) {
      if (!_markingSeenIds.add(id)) continue;
      try {
        await session.markMessageSeen(id);
      } finally {
        _markingSeenIds.remove(id);
      }
    }
  }

  void _openChat(MessengerController ctrl, ChatThread thread) {
    ctrl.setActiveChat(thread.peerId);
    final myId = ctrl.session.localUser.id;
    final unseenIds = thread.messages
        .where((m) => !m.seen && m.senderId != myId && m.id != null)
        .map((m) => m.id!)
        .toList();
    if (unseenIds.isNotEmpty) {
      unawaited(_markIdsSeen(ctrl.session, unseenIds));
    }
  }

  void _replyTo(MessengerController ctrl, ContactEntry contact) {
    ctrl.composeTo(contact, announce: widget.onReply != null);
    widget.onReply?.call(contact);
  }

  String _localAuthorLabel(MessengerSession session) {
    final myName = session.localUser.user.name.trim();
    return myName.isEmpty ? 'YOU' : '$myName (YOU)';
  }

  Future<void> _openMessageDetail(
    MessengerController ctrl,
    ChatThread thread,
    Message message,
  ) async {
    final myId = ctrl.session.localUser.id;
    if (!message.seen && message.senderId != myId && message.id != null) {
      await _markIdsSeen(ctrl.session, [message.id!]);
    }
    if (!mounted) return;

    final isOutgoing = message.senderId == myId;
    final headerLabel = isOutgoing
        ? '${_localAuthorLabel(ctrl.session)} -> ${thread.displayName}'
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
        return Material(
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
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            child: const Text('X'),
                          ),
                        ],
                      ),
                      SizedBox(height: px(4)),
                      Expanded(
                        child: _DecryptedDrawingView(
                          session: ctrl.session,
                          message: message,
                        ),
                      ),
                      if (replyContact != null) ...[
                        SizedBox(height: px(4)),
                        PixelButton(
                          color: PixelPalette.accent,
                          onPressed: () {
                            Navigator.of(dialogContext).pop();
                            _replyTo(ctrl, replyContact);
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
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final now = _currentNow();
    final threads = ctrl.buildChatThreads();
    final openPeerId = ctrl.activeChatPeerId;

    if (openPeerId != null) {
      ChatThread? activeThread;
      for (final thread in threads) {
        if (thread.peerId == openPeerId) {
          activeThread = thread;
          break;
        }
      }
      activeThread ??= ctrl.buildSingleThread(openPeerId, const []);
      return _buildConversationView(context, ctrl, activeThread, now);
    }

    return _buildChatListView(context, ctrl, threads, now);
  }

  Widget _buildChatListView(
    BuildContext context,
    MessengerController ctrl,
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
                _buildChatThreadTile(context, ctrl, threads[index], now),
          ),
        ),
      ],
    );
  }

  Widget _buildChatThreadTile(
    BuildContext context,
    MessengerController ctrl,
    ChatThread thread,
    DateTime now,
  ) {
    final px = PixelScale.of(context);
    final myId = ctrl.session.localUser.id;
    final latest = thread.latestMessage;
    final hasUnread = thread.unreadCount > 0;
    final isOutgoing = latest != null && latest.senderId == myId;
    final timestampLabel = latest != null
        ? MessageTimestampFormatter.formatDiscordTimestamp(
            latest.timestamp,
            now: now,
          )
        : '';

    final snippet = latest == null
        ? 'No sketches yet'
        : isOutgoing
            ? (latest.encrypted
                ? 'You: encrypted sketch'
                : 'You: nearby sketch')
            : (latest.encrypted ? 'Encrypted sketch' : 'Nearby intro sketch');

    return GestureDetector(
      key: Key('chat_thread_${thread.peerId}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _openChat(ctrl, thread),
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
                  session: ctrl.session,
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
    MessengerController ctrl,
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
        if (!didPop) {
          ctrl.setActiveChat(null);
        }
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
                    onPressed: () => ctrl.setActiveChat(null),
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
                      onPressed: () => _replyTo(ctrl, thread.contact!),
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
                              context,
                              ctrl,
                              thread,
                              message,
                              now,
                            ),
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
                onTap: () => _replyTo(ctrl, thread.contact!),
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
    MessengerController ctrl,
    ChatThread thread,
    Message message,
    DateTime now,
  ) {
    final px = PixelScale.of(context);
    final myId = ctrl.session.localUser.id;
    final isOutgoing = message.senderId == myId;
    final authorLabel =
        isOutgoing ? _localAuthorLabel(ctrl.session) : thread.displayName;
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
          onTap: () => _openMessageDetail(ctrl, thread, message),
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
                    session: ctrl.session,
                    message: message,
                  ),
                ),
                if (replyContact != null) ...[
                  SizedBox(height: px(3)),
                  Align(
                    alignment: Alignment.centerRight,
                    child: PixelButton(
                      key: Key('reply_message_$cardId'),
                      onPressed: () => _replyTo(ctrl, replyContact),
                      child: Text(
                        'REPLY TO ${replyContact.displayName.toUpperCase()}',
                      ),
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
      onDismissed: (_) => ctrl.dismissMessage(message),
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

  const _PixelPeerAvatar({required this.label, required this.isNearby});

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
