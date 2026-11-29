import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../drawing_model.dart' show kBitmapHeight, kBitmapWidth;
import '../../message.dart';
import '../../messenger_scope.dart';
import '../../messenger_session.dart';
import '../../widgets/inbox_tab.dart' show DecryptedDrawingView;
import '../pixel_icons.dart';
import '../pixel_motion.dart';
import '../pixel_slide.dart';
import '../pixel_theme.dart';
import '../retro_bevel.dart';
import 'message_viewer.dart';

/// Retro Win95-style window frame matching Figma `window` (`67:15054`).
class RetroWindow extends StatelessWidget {
  final String title;
  final Widget child;
  final bool minimized;
  final int badgeCount;
  final Key? badgeKey;
  final Key? minimizeKey;
  final Key? maximizeKey;
  final Key? closeKey;
  final VoidCallback? onMinimize;
  final VoidCallback? onMaximize;
  final VoidCallback? onClose;

  const RetroWindow({
    super.key,
    required this.title,
    required this.child,
    this.minimized = false,
    this.badgeCount = 0,
    this.badgeKey,
    this.minimizeKey,
    this.maximizeKey,
    this.closeKey,
    this.onMinimize,
    this.onMaximize,
    this.onClose,
    this.fillTitle = false,
  });

  /// When the window is given more height than it needs (e.g. stretched to
  /// match a taller neighbour), grow the title bar instead of leaving a gap.
  /// Requires a bounded height.
  final bool fillTitle;

  @override
  Widget build(BuildContext context) {
    final titleBar = Padding(
      padding: const EdgeInsets.fromLTRB(2.2, 2.0, 2.2, 0),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        alignment: Alignment.centerLeft,
        color: PictoPalette.titleBar,
        padding: const EdgeInsets.fromLTRB(12, 6, 7, 6),
        child: Row(
          children: [
            Expanded(
              child: Text(title, style: PictoText.winTitle),
            ),
            if (badgeCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                key: badgeKey,
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: PictoPalette.white,
                  border: Border.all(
                    color: PictoPalette.outline,
                    width: 2,
                  ),
                ),
                child: Text(
                  '$badgeCount',
                  style: const TextStyle(
                    fontFamily: 'Minecraft',
                    fontSize: 13,
                    color: PictoPalette.titleBar,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (onMinimize != null)
              _WindowControlButton(
                key: minimizeKey,
                label: 'Minimize',
                onPressed: onMinimize,
                child: const Align(
                  alignment: Alignment(0, 0.55),
                  child: SizedBox(
                    width: 14,
                    height: 2.5,
                    child: ColoredBox(color: PictoPalette.outline),
                  ),
                ),
              ),
            if (onMaximize != null) ...[
              const SizedBox(width: 4),
              _WindowControlButton(
                key: maximizeKey,
                label: 'Maximize',
                onPressed: onMaximize,
                child: const PixelGlyph(
                  PixelGlyphType.checkboxSharp,
                  size: 16,
                ),
              ),
            ],
            if (onClose != null) ...[
              const SizedBox(width: 4),
              _WindowControlButton(
                key: closeKey,
                label: 'Close',
                onPressed: onClose,
                child: const FigmaSvg(
                  'assets/figma/window_close_plus.svg',
                  width: 16,
                  height: 16,
                  rotationRadians: -math.pi / 4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    final body = Container(
      margin: const EdgeInsets.fromLTRB(9, 5, 9, 9),
      decoration: BoxDecoration(
        color: PictoPalette.well,
        border: Border.all(color: PictoPalette.wellBorder, width: 2),
      ),
      child: child,
    );
    return RetroBevel(
      outlineWidth: 2.0,
      lightWidth: 2.5,
      darkWidth: 2.5,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (fillTitle) Expanded(child: titleBar) else titleBar,
          if (!minimized)
            if (fillTitle) body else Flexible(child: body),
        ],
      ),
    );
  }
}

class _WindowControlButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final Widget child;

  const _WindowControlButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 30,
      height: 30,
      child: RetroButton(
        semanticLabel: label,
        outlineWidth: 2.0,
        lightWidth: 1.4,
        darkWidth: 1.4,
        onPressed: onPressed,
        child: child,
      ),
    );
  }
}

/// Inbox screen: one retro window per person, and inside a thread one window
/// per sketch. Chrome matches Figma `inbox` (`16:1355`).
class PictoInboxScreen extends StatefulWidget {
  final bool isActive;
  final int steps;
  final Duration duration;
  final VoidCallback onReplyToDraw;
  final Widget bottomMenu;

  const PictoInboxScreen({
    super.key,
    required this.isActive,
    this.steps = PixelMotion.steps,
    this.duration = PixelMotion.duration,
    required this.onReplyToDraw,
    required this.bottomMenu,
  });

  @override
  State<PictoInboxScreen> createState() => _PictoInboxScreenState();
}

class _PictoInboxScreenState extends State<PictoInboxScreen> {
  final Set<String> _minimizedIds = <String>{};
  final Set<String> _markingSeenIds = <String>{};
  MessengerController? _boundCtrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ctrl = MessengerScope.of(context);
    if (_boundCtrl != ctrl) {
      _boundCtrl = ctrl;
    }
    _scheduleMarkOpenThreadSeen();
  }

  @override
  void didUpdateWidget(covariant PictoInboxScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _scheduleMarkOpenThreadSeen();
    }
  }

  /// Marks unseen sketches in the open thread only. The thread list itself
  /// leaves them unread so the badge stays until that person is opened.
  void _scheduleMarkOpenThreadSeen() {
    final ctrl = _boundCtrl;
    if (ctrl == null || !widget.isActive) return;
    final peerId = ctrl.activeChatPeerId;
    if (peerId == null) return;
    final thread = _threadFor(ctrl, peerId);
    if (thread == null) return;
    final myId = ctrl.session.localUser.id;
    final unseenIds = thread.messages
        .where(
          (m) =>
              !m.seen &&
              m.senderId != myId &&
              m.id != null &&
              !_markingSeenIds.contains(m.id),
        )
        .map((m) => m.id!)
        .toList();
    if (unseenIds.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_markIdsSeen(ctrl, unseenIds));
    });
  }

  Future<void> _markIdsSeen(
    MessengerController ctrl,
    Iterable<String> messageIds,
  ) async {
    for (final id in messageIds) {
      if (!_markingSeenIds.add(id)) continue;
      try {
        await ctrl.session.markMessageSeen(id);
      } finally {
        _markingSeenIds.remove(id);
      }
    }
  }

  ChatThread? _threadFor(MessengerController ctrl, String peerId) {
    for (final thread in ctrl.buildChatThreads()) {
      if (thread.peerId == peerId) return thread;
    }
    return null;
  }

  void _openThread(MessengerController ctrl, ChatThread thread) {
    ctrl.setActiveChat(thread.peerId);
    final myId = ctrl.session.localUser.id;
    final unseenIds = thread.messages
        .where((m) => !m.seen && m.senderId != myId && m.id != null)
        .map((m) => m.id!)
        .toList();
    if (unseenIds.isNotEmpty) {
      unawaited(_markIdsSeen(ctrl, unseenIds));
    }
  }

  String _messageTitle(Message message, String peerName, String myId) {
    return message.senderId == myId ? 'To $peerName' : 'From $peerName';
  }

  String _threadTitle(ChatThread thread) => thread.handle;

  void _openViewer(MessengerController ctrl, Message message, String title) {
    final myId = ctrl.session.localUser.id;
    final isOutgoing = message.senderId == myId;
    final replyContact =
        isOutgoing ? null : ctrl.session.getContact(message.senderId);
    Navigator.of(context).push(
      PixelSlideRoute<void>(
        from: PixelEdge.bottom,
        steps: widget.steps,
        duration: widget.duration,
        builder: (ctx) => MessageViewerScreen(
          title: title,
          message: message,
          replyContact: replyContact,
          onReply: replyContact == null
              ? null
              : () {
                  ctrl.composeTo(replyContact, announce: true);
                  Navigator.of(ctx).pop();
                  widget.onReplyToDraw();
                },
        ),
      ),
    );
  }

  void _toggleMinimized(String cardId) {
    setState(() {
      if (!_minimizedIds.add(cardId)) {
        _minimizedIds.remove(cardId);
      }
    });
  }

  Widget _sketchBody({
    required MessengerSession session,
    required Message message,
    required double bodyHeight,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      height: bodyHeight,
      width: double.infinity,
      child: GestureDetector(
        onTap: onTap,
        child: DecryptedDrawingView(session: session, message: message),
      ),
    );
  }

  String _threadCardId(ChatThread thread) => 'thread:${thread.peerId}';

  String _messageCardId(Message message) =>
      message.id ??
      '${message.senderId}_${message.timestamp.toIso8601String()}';

  Widget _threadWindow(
    MessengerController ctrl,
    ChatThread thread,
    double bodyHeight,
    bool fillTitle,
  ) {
    final cardId = _threadCardId(thread);
    final latest = thread.latestMessage;
    final minimized = _minimizedIds.contains(cardId);
    return RetroWindow(
      key: Key('inbox_thread_${thread.peerId}'),
      fillTitle: fillTitle,
      title: _threadTitle(thread),
      badgeCount: thread.unreadCount,
      badgeKey: Key('inbox_thread_badge_${thread.peerId}'),
      minimized: minimized,
      minimizeKey: Key('win_min_thread_${thread.peerId}'),
      maximizeKey: Key('win_max_thread_${thread.peerId}'),
      onMinimize: () => _toggleMinimized(cardId),
      onMaximize: () => _openThread(ctrl, thread),
      child: latest == null
          ? SizedBox(
              height: bodyHeight,
              child: const Center(
                child: Text(
                  'No sketches yet',
                  style: TextStyle(
                    fontFamily: 'Minecraft',
                    fontSize: 14,
                    color: PictoPalette.wellBorder,
                  ),
                ),
              ),
            )
          : _sketchBody(
              session: ctrl.session,
              message: latest,
              bodyHeight: bodyHeight,
              onTap: () => _openThread(ctrl, thread),
            ),
    );
  }

  Widget _messageWindow(
    MessengerController ctrl,
    ChatThread thread,
    Message message,
    double bodyHeight,
    bool fillTitle,
  ) {
    final cardId = _messageCardId(message);
    final title = _messageTitle(
      message,
      thread.handle,
      ctrl.session.localUser.id,
    );
    final minimized = _minimizedIds.contains(cardId);
    return RetroWindow(
      key: Key('inbox_window_$cardId'),
      fillTitle: fillTitle,
      title: title,
      minimized: minimized,
      minimizeKey: Key('win_min_$cardId'),
      maximizeKey: Key('win_max_$cardId'),
      closeKey: Key('win_close_$cardId'),
      onMinimize: () => _toggleMinimized(cardId),
      onMaximize: () => _openViewer(ctrl, message, title),
      onClose: () => ctrl.dismissMessage(message),
      child: _sketchBody(
        session: ctrl.session,
        message: message,
        bodyHeight: bodyHeight,
        onTap: () => _openViewer(ctrl, message, title),
      ),
    );
  }

  Widget _windowScroller({
    required bool landscape,
    required int count,
    required Key listKey,
    required bool Function(int index) isMinimized,
    required Widget Function(int index, double bodyHeight, bool fillTitle)
        itemBuilder,
  }) {
    final padding = landscape
        ? const EdgeInsets.fromLTRB(12, 8, 12, 8)
        : const EdgeInsets.fromLTRB(13, 8, 13, 12);
    const gap = 10.0;
    // Well margins (9 + 9) plus its 2px border on each side.
    const wellInset = 22.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final tileW = (constraints.maxWidth - padding.horizontal - gap) / 2;
        // Portrait previews match the 9:16 draw canvas.
        final bodyHeight = landscape
            ? 80.0
            : math.max(0.0, tileW - wellInset) * kBitmapHeight / kBitmapWidth;
        // Two-column grid built from rows so a minimized window shrinks
        // instead of leaving a fixed-height cell behind.
        return ListView.separated(
          key: listKey,
          padding: padding,
          itemCount: (count + 1) ~/ 2,
          separatorBuilder: (_, __) => const SizedBox(height: gap),
          itemBuilder: (_, row) {
            final left = row * 2;
            final right = left + 1;
            final hasRight = right < count;
            // Match heights only when both windows are in the same state, so
            // a minimized window never stretches to an open neighbour.
            final match = hasRight && isMinimized(left) == isMinimized(right);
            final tiles = Row(
              crossAxisAlignment:
                  match ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
              children: [
                Expanded(child: itemBuilder(left, bodyHeight, match)),
                const SizedBox(width: gap),
                Expanded(
                  child: hasRight
                      ? itemBuilder(right, bodyHeight, match)
                      : const SizedBox.shrink(),
                ),
              ],
            );
            return match ? IntrinsicHeight(child: tiles) : tiles;
          },
        );
      },
    );
  }

  Widget _backBar(MessengerController ctrl) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(13, 8, 13, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: 140,
          height: 44,
          child: RetroButton(
            key: const Key('inbox_back'),
            outlineWidth: 2.2,
            lightWidth: 1.8,
            darkWidth: 1.8,
            onPressed: () => ctrl.setActiveChat(null),
            child: const Text(
              'BACK',
              style: TextStyle(
                fontFamily: 'Minecraft',
                fontSize: 16,
                color: PictoPalette.outline,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    final threads = ctrl.buildChatThreads();
    final openId = ctrl.activeChatPeerId;
    final openThread = openId == null ? null : _threadFor(ctrl, openId);

    final Widget content;
    if (openThread != null) {
      final messages = openThread.messages.reversed.toList();
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _backBar(ctrl),
          Expanded(
            child: _windowScroller(
              landscape: landscape,
              count: messages.length,
              listKey: const Key('inbox_windows_list'),
              isMinimized: (i) =>
                  _minimizedIds.contains(_messageCardId(messages[i])),
              itemBuilder: (i, bodyH, fill) => _messageWindow(
                ctrl,
                openThread,
                messages[i],
                bodyH,
                fill,
              ),
            ),
          ),
        ],
      );
    } else if (threads.isEmpty) {
      content = Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          child: RetroWindow(
            key: const Key('inbox_empty_window'),
            title: 'Inbox',
            child: const SizedBox(
              height: 162,
              width: double.infinity,
              child: Center(
                child: Text(
                  'No messages yet',
                  style: TextStyle(
                    fontFamily: 'Minecraft',
                    fontSize: 14,
                    color: PictoPalette.wellBorder,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    } else {
      content = _windowScroller(
        landscape: landscape,
        count: threads.length,
        listKey: const Key('inbox_threads_list'),
        isMinimized: (i) => _minimizedIds.contains(_threadCardId(threads[i])),
        itemBuilder: (i, bodyH, fill) =>
            _threadWindow(ctrl, threads[i], bodyH, fill),
      );
    }

    if (landscape) {
      return Padding(
        padding: const EdgeInsets.only(right: 12, top: 8, bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: content),
            const SizedBox(width: 8),
            widget.bottomMenu,
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: content),
        Padding(
          padding: const EdgeInsets.fromLTRB(36, 4, 36, 10),
          child: widget.bottomMenu,
        ),
      ],
    );
  }
}
