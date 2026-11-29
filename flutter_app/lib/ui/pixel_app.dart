import 'dart:async';

import 'package:flutter/material.dart';

import '../messenger_scope.dart';
import '../messenger_session.dart';
import '../widgets/address_book_tab.dart';
import '../widgets/drawing_canvas.dart';
import '../widgets/inbox_tab.dart';
import '../widgets/mesh_tab.dart';
import 'pixel_box.dart';
import 'pixel_burger.dart';
import 'pixel_demo.dart' show PixelPaletteButton, PixelPaletteContent;
import 'pixel_motion.dart';
import 'pixel_slide.dart';
import 'pixel_theme.dart';

/// Pixel UI Mesh Sketch app wired to [MessengerScope].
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

/// Pixel stage combining `pixel_demo` chrome & stepped slide panels with live
/// sketch sending, 1-on-1 E2EE/nearby chat, Inbox, Contacts, and Settings.
class PixelAppScreen extends StatefulWidget {
  const PixelAppScreen({super.key});

  @override
  State<PixelAppScreen> createState() => _PixelAppScreenState();
}

class _PixelAppScreenState extends State<PixelAppScreen> {
  String? _openPanel; // 'menu' | 'palette' | 'chat' | 'recipient'
  bool _toastOpen = false;
  int _steps = PixelMotion.steps;
  int _durationMs = PixelMotion.duration.inMilliseconds;
  String _toastText = '';
  Timer? _toastTimer;
  StreamSubscription<({String text, Duration duration})>? _noticeSub;
  MessengerController? _boundCtrl;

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
    _toastTimer?.cancel();
    _noticeSub?.cancel();
    super.dispose();
  }

  void _togglePanel(String? panel) {
    setState(() => _openPanel = _openPanel == panel ? null : panel);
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

  void _pushPage(
    String title,
    PixelEdge from,
    Widget Function(BuildContext) body,
  ) {
    setState(() => _openPanel = null);
    Navigator.of(context).push(
      PixelSlideRoute<void>(
        from: from,
        steps: _steps,
        duration: _duration,
        builder: (ctx) => Scaffold(
          backgroundColor: PixelPalette.paper,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.all(PixelScale.of(ctx)(4)),
                  child: Row(
                    children: [
                      PixelButton(
                        key: const Key('pixel_page_back'),
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('< BACK'),
                      ),
                      SizedBox(width: PixelScale.of(ctx)(4)),
                      Expanded(child: Text(title, style: PixelText.title)),
                    ],
                  ),
                ),
                Expanded(child: body(ctx)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final session = ctrl.session;
    final px = PixelScale.of(context);
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    final gap = SizedBox.square(dimension: px(3));

    final unread = ctrl.unreadCount;
    final recipient = ctrl.selectedRecipient;
    final hasUnicast = session.activeUnicast != null;
    final peers = session.nearbyPeers.length;

    final burger = PixelBurgerButton(
      key: const Key('pixel_burger'),
      open: _openPanel == 'menu',
      duration: _duration,
      onPressed: () => _togglePanel('menu'),
    );
    final recipientBtn = PixelButton(
      key: const Key('pixel_recipient_button'),
      onPressed: () => _togglePanel('recipient'),
      child: Text(
        recipient != null
            ? 'TO: ${recipient.displayName}'
            : '${hasUnicast ? 'INTRO' : 'MESH'} · $peers',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final syncPill = PixelBox(
      shadow: 0,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: Text(
        session.isSyncActive ? 'SYNC:$peers' : 'PAUSED',
        style: PixelText.caption.copyWith(
          color: session.isSyncActive
              ? PixelPalette.success
              : PixelPalette.warning,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    // Things that change the drawing, kept apart from chat/send.
    List<Widget> canvasTools() {
      return [
        PixelPaletteButton(
          controller: ctrl.canvas,
          onPressed: () => _togglePanel('palette'),
        ),
        if (ctrl.canvas.hasSelectedText)
          PixelButton(
            key: const Key('pixel_text_done'),
            color: PixelPalette.ink,
            onPressed: ctrl.canvas.commitText,
            child: Text(
              'DONE',
              style: PixelText.label.copyWith(color: PixelPalette.paper),
            ),
          ),
        PixelButton(
          key: const Key('pixel_undo'),
          onPressed: ctrl.canvas.canUndo ? ctrl.canvas.undo : null,
          child: const Text('UNDO'),
        ),
        PixelButton(
          key: const Key('pixel_clear'),
          onPressed: ctrl.canvas.hasContent || ctrl.canvas.canUndo
              ? ctrl.canvas.clear
              : null,
          child: const Text('CLEAR'),
        ),
      ];
    }

    List<Widget> appActions() {
      final canSend = ctrl.canvas.hasContent && !ctrl.isSending;
      return [
        if (landscape) recipientBtn,
        PixelButton(
          key: const Key('pixel_open_chat'),
          color: unread > 0 ? PixelPalette.accent : PixelPalette.panel,
          onPressed: () {
            if (_openPanel != 'chat' &&
                ctrl.activeChatPeerId == null &&
                recipient != null) {
              ctrl.setActiveChat(recipient.userId);
            }
            _togglePanel('chat');
          },
          child: Text(
            unread > 0 ? 'CHAT ($unread)' : 'CHAT',
            style: PixelText.label.copyWith(
              color: unread > 0 ? PixelPalette.paper : PixelPalette.ink,
            ),
          ),
        ),
        PixelButton(
          key: const Key('pixel_send'),
          color: recipient != null ? PixelPalette.success : PixelPalette.accent,
          onPressed: canSend ? ctrl.sendSketch : null,
          child: Text(
            ctrl.isSending
                ? '...'
                : (recipient == null && hasUnicast ? 'REPLACE' : 'SEND'),
            style: PixelText.label.copyWith(
              color: canSend ? PixelPalette.paper : PixelPalette.muted,
            ),
          ),
        ),
      ];
    }

    return ColoredBox(
      color: PixelPalette.surface,
      child: SafeArea(
        child: Flex(
          direction: landscape ? Axis.horizontal : Axis.vertical,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.all(px(3)),
              child: landscape
                  ? Column(children: [burger, gap, syncPill])
                  : Row(
                      children: [
                        burger,
                        gap,
                        Expanded(child: recipientBtn),
                        gap,
                        syncPill,
                      ],
                    ),
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DrawingCanvas(
                      controller: ctrl.canvas,
                      adaptiveOrientation: true,
                      showToolbar: false,
                      fullBleed: true,
                      showDrawHereGuide: true,
                    ),
                  ),
                  PixelSlidePanel(
                    key: const Key('pixel_menu_panel'),
                    open: _openPanel == 'menu',
                    edge: PixelEdge.left,
                    extent: landscape ? size.width * 0.42 : size.width * 0.74,
                    steps: _steps,
                    duration: _duration,
                    onDismiss: () => _togglePanel(null),
                    child: PixelBox(
                      cornerSteps: 0,
                      shadow: 3,
                      padding: const EdgeInsets.all(6),
                      child: SingleChildScrollView(
                        child: _buildMenu(ctrl, px, unread),
                      ),
                    ),
                  ),
                  PixelSlidePanel(
                    key: const Key('pixel_palette_panel'),
                    open: _openPanel == 'palette',
                    edge: landscape ? PixelEdge.right : PixelEdge.bottom,
                    extent: landscape ? size.width * 0.42 : null,
                    steps: _steps,
                    duration: _duration,
                    onDismiss: () => _togglePanel(null),
                    child: PixelBox(
                      cornerSteps: landscape ? 0 : 2,
                      shadow: 0,
                      padding: const EdgeInsets.all(8),
                      child: SingleChildScrollView(
                        child: PixelPaletteContent(
                          controller: ctrl.canvas,
                          onTextTool: () {
                            _togglePanel(null);
                            ctrl.canvas.beginText();
                          },
                        ),
                      ),
                    ),
                  ),
                  PixelSlidePanel(
                    key: const Key('pixel_recipient_panel'),
                    open: _openPanel == 'recipient',
                    edge: PixelEdge.top,
                    steps: _steps,
                    duration: _duration,
                    onDismiss: () => _togglePanel(null),
                    child: PixelBox(
                      cornerSteps: 0,
                      padding: const EdgeInsets.all(6),
                      child: _buildRecipientSheet(ctrl, px),
                    ),
                  ),
                  PixelSlidePanel(
                    key: const Key('pixel_chat_panel'),
                    open: _openPanel == 'chat',
                    edge: PixelEdge.right,
                    extent: landscape ? size.width * 0.52 : size.width * 0.88,
                    steps: _steps,
                    duration: _duration,
                    onDismiss: () => _togglePanel(null),
                    child: SizedBox(
                      height: size.height,
                      child: PixelBox(
                        cornerSteps: 0,
                        padding: const EdgeInsets.all(4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                PixelButton(
                                  key: const Key('pixel_chat_close'),
                                  onPressed: () => _togglePanel(null),
                                  child: const Text('>'),
                                ),
                                SizedBox(width: px(4)),
                                const Text('CHATS', style: PixelText.title),
                              ],
                            ),
                            SizedBox(height: px(2)),
                            Expanded(
                              child: Material(
                                color: Colors.transparent,
                                child: InboxTab(
                                  isActiveTab: _openPanel == 'chat',
                                  onReply: (_) => _togglePanel(null),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  PixelSlidePanel(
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
                ],
              ),
            ),
            ListenableBuilder(
              listenable: ctrl.canvas,
              builder: (_, __) => Padding(
                padding: EdgeInsets.all(px(3)),
                child: landscape
                    ? SingleChildScrollView(
                        child: IntrinsicWidth(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final t in canvasTools()) ...[t, gap],
                              SizedBox(height: px(6)),
                              for (final t in appActions()) ...[t, gap],
                            ],
                          ),
                        ),
                      )
                    : Wrap(
                        spacing: px(8),
                        runSpacing: px(3),
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Wrap(
                            spacing: px(2),
                            runSpacing: px(2),
                            children: canvasTools(),
                          ),
                          Wrap(
                            spacing: px(2),
                            runSpacing: px(2),
                            children: appActions(),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenu(MessengerController ctrl, PixelScale px, int unread) {
    final session = ctrl.session;
    final name = session.localUser.user.name.trim();
    Widget stepRow(
            String label, String val, VoidCallback dec, VoidCallback inc) =>
        Row(
          children: [
            Expanded(child: Text(label, style: PixelText.label)),
            PixelButton(onPressed: dec, child: const Text('-')),
            SizedBox(
              width: px(32),
              child: Text(val, textAlign: TextAlign.center),
            ),
            PixelButton(onPressed: inc, child: const Text('+')),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('MESH SKETCH', style: PixelText.title),
        Text(
          '${name.isEmpty ? 'Anonymous' : name} · ${session.nearbyPeers.length} nearby',
          style: PixelText.caption,
        ),
        SizedBox(height: px(4)),
        PixelButton(
          key: const Key('pixel_menu_inbox'),
          onPressed: () => _pushPage(
            'INBOX',
            PixelEdge.right,
            (ctx) => InboxTab(onReply: (_) => Navigator.of(ctx).pop()),
          ),
          child: Text(unread > 0 ? 'INBOX ($unread)' : 'INBOX'),
        ),
        SizedBox(height: px(3)),
        PixelButton(
          key: const Key('pixel_menu_contacts'),
          onPressed: () => _pushPage(
            'CONTACTS',
            PixelEdge.right,
            (ctx) => ListView(
              padding: EdgeInsets.fromLTRB(px(4), px(2), px(4), px(8)),
              children: [
                AddressBookCard(onCompose: (_) => Navigator.of(ctx).pop()),
                SizedBox(height: px(4)),
                const NearbyPeersCard(),
              ],
            ),
          ),
          child: Text('CONTACTS (${session.contacts.length})'),
        ),
        SizedBox(height: px(3)),
        PixelButton(
          key: const Key('pixel_menu_settings'),
          onPressed: () => _pushPage(
            'SETTINGS',
            PixelEdge.bottom,
            (_) => ListView(
              padding: EdgeInsets.fromLTRB(px(4), px(2), px(4), px(8)),
              children: [
                const ThisDeviceCard(),
                SizedBox(height: px(4)),
                const SyncSettingsCard(),
              ],
            ),
          ),
          child: const Text('SETTINGS'),
        ),
        SizedBox(height: px(5)),
        const Text('MOTION TUNING', style: PixelText.caption),
        SizedBox(height: px(2)),
        stepRow(
          'Steps',
          '$_steps',
          () => setState(() => _steps = (_steps - 1).clamp(1, 60)),
          () => setState(() => _steps = (_steps + 1).clamp(1, 60)),
        ),
        SizedBox(height: px(2)),
        stepRow(
          'ms',
          '$_durationMs',
          () => setState(() => _durationMs = (_durationMs - 40).clamp(0, 1000)),
          () => setState(() => _durationMs = (_durationMs + 40).clamp(0, 1000)),
        ),
      ],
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
            _togglePanel(null);
          },
          child: Text(
            'MAIN UNICAST (${session.nearbyPeers.length} NEARBY)',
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
                    _togglePanel(null);
                  },
                  child: const Text('EDIT INTRO', textAlign: TextAlign.center),
                ),
              ),
              SizedBox(width: px(2)),
              Expanded(
                child: PixelButton(
                  key: const Key('pixel_clear_unicast'),
                  color: PixelPalette.danger,
                  onPressed: ctrl.clearActiveUnicast,
                  child: Text(
                    'STOP INTRO',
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
              _togglePanel(null);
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
