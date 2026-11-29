import 'dart:async';

import 'package:flutter/widgets.dart';

import '../messenger_scope.dart';
import '../messenger_session.dart';
import 'pictochat/bottom_menu.dart';
import 'pictochat/draw_screen.dart';
import 'pictochat/home_screen.dart';
import 'pictochat/inbox_screen.dart';
import 'pictochat/settings_screen.dart';
import 'pixel_box.dart';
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

  void _go(PictoScreen next) {
    if (_screen == next) {
      if (_recipientOpen) setState(() => _recipientOpen = false);
      return;
    }
    final forward = next.index >= _screen.index;
    setState(() {
      _recipientOpen = false;
      _transitionEdge = forward ? PixelEdge.right : PixelEdge.left;
      _screen = next;
    });
    _transitionCtrl.duration = _duration;
    _transitionCtrl.forward(from: 0);
  }

  void _toggleRecipientSheet() {
    setState(() => _recipientOpen = !_recipientOpen);
  }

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
      onSelect: _go,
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
                      onNavigate: _go,
                      bottomMenu: bottomMenu,
                    ),
                    PictoDrawScreen(
                      onTapRecipient: _toggleRecipientSheet,
                      bottomMenu: bottomMenu,
                    ),
                    PictoInboxScreen(
                      isActive: _screen == PictoScreen.inbox,
                      steps: _steps,
                      duration: _duration,
                      onReplyToDraw: () => _go(PictoScreen.draw),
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
              onDismiss: () => setState(() => _recipientOpen = false),
              child: PixelBox(
                cornerSteps: 0,
                padding: const EdgeInsets.all(6),
                child: _buildRecipientSheet(ctrl, px),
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
                child: Padding(
                  padding: EdgeInsets.all(px(3)),
                  child: PixelBox(
                    color: PixelPalette.ink,
                    borderColor: PixelPalette.ink,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Text(
                      _toastText,
                      key: const Key('pixel_toast_text'),
                      style: const TextStyle(
                        fontFamily: PixelText.family,
                        color: PixelPalette.paper,
                        fontSize: 13,
                      ),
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

  Widget _buildRecipientSheet(MessengerController ctrl, PixelScale px) {
    final session = ctrl.session;
    final selected = ctrl.selectedRecipient;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('SEND TARGET', style: PixelText.title),
        SizedBox(height: px(3)),
        PixelButton(
          key: const Key('pixel_pick_unicast'),
          color: selected == null ? PixelPalette.accent : PixelPalette.panel,
          onPressed: () {
            ctrl.selectRecipient(null);
            setState(() => _recipientOpen = false);
          },
          child: Text(
            'BROADCAST (${session.nearbyPeers.length} NEARBY)',
            style: PixelText.label.copyWith(
              color: selected == null ? PixelPalette.paper : PixelPalette.ink,
            ),
          ),
        ),
        if (session.activeUnicast != null) ...[
          SizedBox(height: px(2)),
          Row(
            children: [
              Expanded(
                child: PixelButton(
                  key: const Key('pixel_edit_unicast'),
                  onPressed: () {
                    ctrl.loadActiveUnicastOntoCanvas();
                    setState(() => _recipientOpen = false);
                  },
                  child:
                      const Text('EDIT BROADCAST', textAlign: TextAlign.center),
                ),
              ),
              SizedBox(width: px(2)),
              Expanded(
                child: PixelButton(
                  key: const Key('pixel_clear_unicast'),
                  color: PixelPalette.danger,
                  onPressed: ctrl.clearActiveUnicast,
                  child: Text(
                    'STOP BROADCAST',
                    textAlign: TextAlign.center,
                    style: PixelText.label.copyWith(color: PixelPalette.paper),
                  ),
                ),
              ),
            ],
          ),
        ],
        for (final c in session.contacts) ...[
          SizedBox(height: px(2)),
          PixelButton(
            key: Key('pixel_pick_contact_${c.userId}'),
            color: selected?.userId == c.userId
                ? PixelPalette.success
                : PixelPalette.panel,
            onPressed: () {
              ctrl.composeTo(c, announce: true);
              setState(() => _recipientOpen = false);
            },
            child: Text(
              '${c.displayName} (${c.hasPublicKey ? 'E2EE' : 'NO KEY'})',
              style: PixelText.label.copyWith(
                color: selected?.userId == c.userId
                    ? PixelPalette.paper
                    : PixelPalette.ink,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
