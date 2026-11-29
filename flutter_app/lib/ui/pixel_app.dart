import 'dart:async';

import 'package:flutter/widgets.dart';

import '../messenger_scope.dart';
import '../messenger_session.dart';
import '../sound_effects.dart';
import 'pictochat/bottom_menu.dart';
import 'pictochat/draw_screen.dart';
import 'pictochat/home_screen.dart';
import 'pictochat/inbox_screen.dart';
import 'pictochat/recipient_sheet.dart';
import 'pictochat/settings_screen.dart';
import 'pixel_motion.dart';
import 'pixel_slide.dart';
import 'pixel_theme.dart';

/// Pictochat-styled Mesh Sketch app wired to [MessengerScope].
///
/// Run with: `flutter run`
class PixelApp extends StatelessWidget {
  final MessengerSession? injectedSession;

  const PixelApp({super.key, this.injectedSession});

  @override
  Widget build(BuildContext context) {
    return MessengerAppHost(
      injectedSession: injectedSession,
      home: const PixelAppScreen(),
    );
  }
}

/// Top-level Pictochat shell: Home (DS shell), Draw, Inbox, and Settings with
/// stepped transitions, recipient sheet, and toast notices.
class PixelAppScreen extends StatefulWidget {
  const PixelAppScreen({super.key});

  @override
  State<PixelAppScreen> createState() => _PixelAppScreenState();
}

class _PixelAppScreenState extends State<PixelAppScreen>
    with SingleTickerProviderStateMixin {
  PictoScreen _screen = PictoScreen.home;
  String? _replyPeerId;
  bool _recipientOpen = false;
  bool _toastOpen = false;
  int _steps = PixelMotion.steps;
  int _durationMs = PixelMotion.duration.inMilliseconds;
  String _toastText = '';
  Timer? _toastTimer;
  StreamSubscription<({String text, Duration duration})>? _noticeSub;
  MessengerController? _boundCtrl;

  late final AnimationController _transitionCtrl = AnimationController(
    vsync: this,
    value: 1,
  );
  PixelEdge _transitionEdge = PixelEdge.right;

  Duration get _duration => Duration(milliseconds: _durationMs);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ctrl = MessengerScope.read(context);
    if (_boundCtrl != ctrl) {
      _noticeSub?.cancel();
      _boundCtrl = ctrl;
      _noticeSub = ctrl.notices.listen((n) => _showToast(n.text));
    }
  }

  @override
  void dispose() {
    _transitionCtrl.dispose();
    _toastTimer?.cancel();
    _noticeSub?.cancel();
    super.dispose();
  }

  /// Nav button press (bottom menu, home DRAW/INBOX).
  void _navPress(PictoScreen next) {
    SoundEffects.play(Sfx.openHoldLow);
    _go(next);
  }

  void _go(PictoScreen next) {
    if (_screen == next) {
      _setRecipientOpen(false, silent: true);
      return;
    }
    final forward = next.index >= _screen.index;
    _setRecipientOpen(false, silent: true);
    setState(() {
      _transitionEdge = forward ? PixelEdge.right : PixelEdge.left;
      if (next != PictoScreen.draw) _replyPeerId = null;
      _screen = next;
    });
    _transitionCtrl.duration = _duration;
    _transitionCtrl.forward(from: 0);
  }

  void _setRecipientOpen(bool open, {bool silent = false}) {
    if (_recipientOpen == open) return;
    if (!silent) SoundEffects.play(open ? Sfx.open : Sfx.close);
    setState(() => _recipientOpen = open);
  }

  Future<void> _sendSketch(MessengerController ctrl) async {
    final replyPeerId = _replyPeerId;
    final isReply =
        replyPeerId != null && ctrl.selectedRecipient?.userId == replyPeerId;
    final sent = await ctrl.sendSketch();
    if (!mounted ||
        !sent ||
        _screen != PictoScreen.draw ||
        _replyPeerId != replyPeerId) {
      return;
    }
    _replyPeerId = null;
    if (isReply) {
      ctrl.setActiveChat(replyPeerId);
      _go(PictoScreen.inbox);
    }
  }

  void _toggleRecipientSheet() => _setRecipientOpen(!_recipientOpen);

  void _showToast(String text) {
    _toastTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _toastText = text;
      _toastOpen = true;
    });
    _toastTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _toastOpen = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final px = PixelScale.of(context);
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    final unread = ctrl.unreadCount;

    final bottomMenu = PictoBottomMenu(
      current: _screen,
      unreadCount: unread,
      direction: landscape ? Axis.vertical : Axis.horizontal,
      onSelect: _navPress,
    );

    final transitionProgress = CurvedAnimation(
      parent: _transitionCtrl,
      curve: SteppedCurve(_steps),
    );

    return ColoredBox(
      color: PictoPalette.background,
      child: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: transitionProgress,
                builder: (context, child) => PixelSlide(
                  progress: transitionProgress.value,
                  edge: _transitionEdge,
                  unit: px.unit,
                  child: child,
                ),
                child: IndexedStack(
                  index: _screen.index,
                  children: [
                    PictoHomeScreen(
                      onNavigate: _navPress,
                      bottomMenu: bottomMenu,
                    ),
                    PictoDrawScreen(
                      onTapRecipient: _toggleRecipientSheet,
                      onSend: () => _sendSketch(ctrl),
                      bottomMenu: bottomMenu,
                    ),
                    PictoInboxScreen(
                      isActive: _screen == PictoScreen.inbox,
                      steps: _steps,
                      duration: _duration,
                      onReplyToDraw: () {
                        _replyPeerId = ctrl.selectedRecipient?.userId;
                        _go(PictoScreen.draw);
                      },
                      bottomMenu: bottomMenu,
                    ),
                    PictoSettingsScreen(
                      steps: _steps,
                      durationMs: _durationMs,
                      onDecSteps: () =>
                          setState(() => _steps = (_steps - 1).clamp(1, 60)),
                      onIncSteps: () =>
                          setState(() => _steps = (_steps + 1).clamp(1, 60)),
                      onDecDuration: () => setState(
                        () => _durationMs = (_durationMs - 40).clamp(0, 1000),
                      ),
                      onIncDuration: () => setState(
                        () => _durationMs = (_durationMs + 40).clamp(0, 1000),
                      ),
                      onComposeToDraw: () => _go(PictoScreen.draw),
                      bottomMenu: bottomMenu,
                    ),
                  ],
                ),
              ),
            ),
            PixelSlidePanel(
              key: const Key('pixel_recipient_panel'),
              open: _recipientOpen,
              edge: PixelEdge.top,
              steps: _steps,
              duration: _duration,
              onDismiss: () => _setRecipientOpen(false),
              child: PictoRecipientSheet(
                onClose: () => _setRecipientOpen(false),
              ),
            ),
            IgnorePointer(
              child: PixelSlidePanel(
                key: const Key('pixel_toast_panel'),
                open: _toastOpen,
                edge: PixelEdge.top,
                scrim: false,
                steps: _steps,
                duration: _duration,
                child: Container(
                  margin: const EdgeInsets.fromLTRB(13, 8, 13, 0),
                  decoration: BoxDecoration(
                    color: PictoPalette.titleBar,
                    border: Border.all(color: PictoPalette.outline, width: 2),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Text(
                    _toastText,
                    key: const Key('pixel_toast_text'),
                    style: const TextStyle(
                      fontFamily: 'Minecraft',
                      color: PictoPalette.white,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
