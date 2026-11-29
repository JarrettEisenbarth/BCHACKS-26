import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../message.dart';
import '../../messenger_scope.dart';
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
    this.minimizeKey,
    this.maximizeKey,
    this.closeKey,
    this.onMinimize,
    this.onMaximize,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return RetroBevel(
      outlineWidth: 2.0,
      lightWidth: 2.5,
      darkWidth: 2.5,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2.2, 2.0, 2.2, 0),
            child: Container(
              height: 28.3,
              color: PictoPalette.titleBar,
              padding: const EdgeInsets.only(left: 10, right: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PictoText.winTitle,
                    ),
                  ),
                  if (onMinimize != null)
                    _WindowControlButton(
                      key: minimizeKey,
                      label: 'Minimize',
                      onPressed: onMinimize,
                      child: const Align(
                        alignment: Alignment(0, 0.55),
                        child: SizedBox(
                          width: 10.2,
                          height: 1.4,
                          child: ColoredBox(color: PictoPalette.outline),
                        ),
                      ),
                    ),
                  if (onMaximize != null) ...[
                    const SizedBox(width: 2),
                    _WindowControlButton(
                      key: maximizeKey,
                      label: 'Maximize',
                      onPressed: onMaximize,
                      child: const PixelGlyph(
                        PixelGlyphType.checkboxSharp,
                        size: 11.05,
                      ),
                    ),
                  ],
                  if (onClose != null) ...[
                    const SizedBox(width: 2),
                    _WindowControlButton(
                      key: closeKey,
                      label: 'Close',
                      onPressed: onClose,
                      child: const FigmaSvg(
                        'assets/figma/window_close_plus.svg',
                        width: 10.66,
                        height: 10.66,
                        rotationRadians: -math.pi / 4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (!minimized)
            Flexible(
              child: Container(
                margin: const EdgeInsets.fromLTRB(9, 5, 9, 9),
                decoration: BoxDecoration(
                  color: PictoPalette.well,
                  border: Border.all(color: PictoPalette.wellBorder, width: 2),
                ),
                child: child,
              ),
            ),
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
      width: 16.4,
      height: 16.0,
      child: RetroButton(
        semanticLabel: label,
        outlineWidth: 1.48,
        lightWidth: 0.85,
        darkWidth: 0.85,
        onPressed: onPressed,
        child: child,
      ),
    );
  }
}

/// Inbox screen matching Figma `inbox` (`16:1355`): one retro window per
/// message (both received and sent), newest first.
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
    _scheduleMarkVisibleSeen();
  }

  @override
  void didUpdateWidget(covariant PictoInboxScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive) {
      _scheduleMarkVisibleSeen();
    }
  }

  void _scheduleMarkVisibleSeen() {
    final ctrl = _boundCtrl;
    if (ctrl == null || !widget.isActive) return;
    final myId = ctrl.session.localUser.id;
    final unseenIds = ctrl.session.messages
        .where(
          (m) =>
              !ctrl.isDismissed(m) &&
              !m.seen &&
              m.senderId != myId &&
              m.id != null &&
              !_markingSeenIds.contains(m.id),
        )
        .map((m) => m.id!)
        .toList();
    if (unseenIds.isEmpty) return;
    _markingSeenIds.addAll(unseenIds);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      for (final id in unseenIds) {
        try {
          await ctrl.session.markMessageSeen(id);
        } finally {
          _markingSeenIds.remove(id);
        }
      }
    });
  }

  String _windowTitle(MessengerController ctrl, Message m) {
    final session = ctrl.session;
    final myId = session.localUser.id;
    final isOutgoing = m.senderId == myId;
    if (isOutgoing) {
      final recipientId = m.recipientId;
      if (recipientId == null || recipientId.isEmpty) {
        return 'To Mesh';
      }
      final contact = session.getContact(recipientId);
      final user = session.usersById[recipientId];
      final name = (contact?.displayName ?? user?.name ?? '').trim();
      final fallback = recipientId.length <= 8
          ? recipientId
          : recipientId.substring(0, 8);
      return 'To ${name.isEmpty ? fallback : name}';
    }
    final contact = session.getContact(m.senderId);
    final user = session.usersById[m.senderId];
    final name =
        (contact?.displayName ?? m.senderName ?? user?.name ?? '').trim();
    final fallback =
        m.senderId.length <= 8 ? m.senderId : m.senderId.substring(0, 8);
    return 'From ${name.isEmpty ? fallback : name}';
  }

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

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final session = ctrl.session;
    final myId = session.localUser.id;
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;

    final messages = session.messages
        .where((m) => !ctrl.isDismissed(m))
        .where(
          (m) =>
              m.senderId != myId ||
              (m.recipientId != null && m.recipientId!.isNotEmpty),
        )
        .toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    Widget buildWindow(Message m, double bodyHeight) {
      final cardId = m.id ?? '${m.senderId}_${m.timestamp.toIso8601String()}';
      final title = _windowTitle(ctrl, m);
      final minimized = _minimizedIds.contains(cardId);
      return RetroWindow(
        key: Key('inbox_window_$cardId'),
        title: title,
        minimized: minimized,
        minimizeKey: Key('win_min_$cardId'),
        maximizeKey: Key('win_max_$cardId'),
        closeKey: Key('win_close_$cardId'),
        onMinimize: () => setState(() {
          if (minimized) {
            _minimizedIds.remove(cardId);
          } else {
            _minimizedIds.add(cardId);
          }
        }),
        onMaximize: () => _openViewer(ctrl, m, title),
        onClose: () => ctrl.dismissMessage(m),
        child: SizedBox(
          height: bodyHeight,
          width: double.infinity,
          child: GestureDetector(
            onTap: () => _openViewer(ctrl, m, title),
            child: DecryptedDrawingView(session: session, message: m),
          ),
        ),
      );
    }

    final Widget content;
    if (messages.isEmpty) {
      content = Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          child: RetroWindow(
            key: const Key('inbox_empty_window'),
            title: 'Inbox',
            child: SizedBox(
              height: 162,
              width: double.infinity,
              child: const Center(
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
    } else if (landscape) {
      content = GridView.builder(
        key: const Key('inbox_windows_list'),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          mainAxisExtent: 200,
        ),
        itemCount: messages.length,
        itemBuilder: (_, i) => buildWindow(messages[i], 148),
      );
    } else {
      final windowW = math.max(200.0, size.width - 26);
      // Match Figma ratio (162.2 / 369 ≈ 0.44).
      final bodyH = (windowW * 162.185 / 369.0).clamp(140.0, 220.0);
      content = ListView.separated(
        key: const Key('inbox_windows_list'),
        padding: const EdgeInsets.fromLTRB(13, 8, 13, 12),
        itemCount: messages.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => buildWindow(messages[i], bodyH),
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
