import 'dart:async';

import 'package:flutter/material.dart';

import '../address_book_store.dart';
import '../drawing_model.dart';
import '../message.dart';
import '../messenger_session.dart';
import '../theme.dart';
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

/// Pixel UI Mesh Sketch app wired to [MessengerSession].
///
/// Run with: `flutter run -t lib/main_pixel_app.dart`
class PixelApp extends StatefulWidget {
  final MessengerSession? injectedSession;

  const PixelApp({super.key, this.injectedSession});

  @override
  State<PixelApp> createState() => _PixelAppState();
}

class _PixelAppState extends State<PixelApp> {
  MessengerSession? _session;
  Object? _error;

  @override
  void initState() {
    super.initState();
    if (widget.injectedSession != null) {
      _session = widget.injectedSession;
    } else {
      DittoMessengerSession.open().then(
        (s) {
          if (!mounted) {
            s.disposeSession();
            return;
          }
          setState(() => _session = s);
        },
        onError: (Object e) {
          if (mounted) {
            setState(() => _error = e);
          }
        },
      );
    }
  }

  @override
  void dispose() {
    if (widget.injectedSession == null) {
      _session?.disposeSession();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return MaterialApp(
      title: 'Mesh Sketch',
      debugShowCheckedModeBanner: false,
      theme: buildMeshSketchTheme(),
      home: DefaultTextStyle(
        style: PixelText.body,
        child: session != null
            ? PixelAppScreen(session: session)
            : ColoredBox(
                color: PixelPalette.surface,
                child: SafeArea(
                  child: Center(
                    child: PixelBox(
                      borderColor: _error != null
                          ? PixelPalette.danger
                          : PixelPalette.outline,
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        _error != null
                            ? 'DITTO ERROR\n$_error'
                            : 'STARTING MESH RADIO...',
                        style: PixelText.body,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// Pixel stage combining `pixel_demo` chrome & stepped slide panels with live
/// sketch sending, 1-on-1 E2EE/nearby chat, Inbox, Contacts, and Settings.
class PixelAppScreen extends StatefulWidget {
  final MessengerSession session;

  const PixelAppScreen({super.key, required this.session});

  @override
  State<PixelAppScreen> createState() => _PixelAppScreenState();
}

class _PixelAppScreenState extends State<PixelAppScreen> {
  final DrawingCanvasController _canvas = DrawingCanvasController();
  late final TextEditingController _nameController;
  final Set<String> _dismissedIds = {};
  final Set<String> _dismissedBatchIds = {};

  String? _openPanel; // 'menu' | 'palette' | 'chat' | 'recipient'
  bool _toastOpen = false;
  bool _isSending = false;
  String? _selectedRecipientId;
  String? _activeChatPeerId;
  int _steps = PixelMotion.steps;
  int _durationMs = PixelMotion.duration.inMilliseconds;
  Timer? _toastTimer;
  String _toastText = '';

  Duration get _duration => Duration(milliseconds: _durationMs);
  MessengerSession get _session => widget.session;

  ContactEntry? get _recipient => _selectedRecipientId == null
      ? null
      : _session.getContact(_selectedRecipientId!);

  bool _isDismissed(Message m) =>
      (m.id != null && _dismissedIds.contains(m.id)) ||
      (m.batchId != null && _dismissedBatchIds.contains(m.batchId));

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: _session.localUser.user.name);
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    _canvas.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _togglePanel(String? panel) {
    setState(() => _openPanel = _openPanel == panel ? null : panel);
  }

  void _showToast(String text) {
    _toastTimer?.cancel();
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

  void _addressContact(ContactEntry c) {
    setState(() {
      _selectedRecipientId = c.userId;
      _activeChatPeerId = c.userId;
      _openPanel = null;
    });
    _showToast('Addressing ${c.displayName}');
  }

  Future<void> _sendSketch() async {
    if (!_canvas.hasContent || _isSending) return;
    final payload = _canvas.toPayload();
    if (payload.isEmpty) return;
    if (payload.encodedSize > kMaxEncodedBytes) {
      _showToast('Sketch too detailed for mesh');
      return;
    }
    setState(() => _isSending = true);
    try {
      final res = await _session.sendSketch(payload, recipient: _recipient);
      if (!mounted) return;
      _canvas.clear();
      if (res.isDirect && res.directRecipient != null) {
        _showToast(
          'Encrypted sketch sent to ${res.directRecipient!.displayName}',
        );
      } else {
        final verb = res.replacedPreviousUnicast ? 'updated' : 'set';
        final n = res.recipientCount;
        _showToast(
          n == 0
              ? 'Main unicast $verb — broadcasting to new peers'
              : 'Main unicast $verb — sent to $n ${n == 1 ? 'peer' : 'peers'}',
        );
      }
    } catch (e) {
      if (mounted) {
        _showToast('Send failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  Future<void> _deleteMessage(Message m) async {
    final id = m.id;
    if (id == null) return;
    final myId = _session.localUser.id;
    setState(() {
      _dismissedIds.add(id);
      if (m.senderId == myId && m.batchId != null) {
        _dismissedBatchIds.add(m.batchId!);
      }
    });
    await _session.deleteMessage(m);
    if (mounted) {
      _showToast(
        m.senderId == myId && !m.encrypted
            ? 'Cleared active unicast'
            : 'Sketch deleted',
      );
    }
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
        builder: (ctx) => DefaultTextStyle(
          style: PixelText.body,
          child: Scaffold(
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
      ),
    );
  }

  Widget _buildInbox({required bool active, VoidCallback? onBeforeReply}) =>
      Material(
        color: Colors.transparent,
        child: InboxTab(
          session: _session,
          dismissedIds: _dismissedIds,
          dismissedBatchIds: _dismissedBatchIds,
          isActiveTab: active,
          activeChatPeerId: _activeChatPeerId,
          onActiveChatChanged: (id) => setState(() => _activeChatPeerId = id),
          onDismissMessage: _deleteMessage,
          onReplyToContact: (c) {
            onBeforeReply?.call();
            _addressContact(c);
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _session,
      builder: (context, _) {
        if (_selectedRecipientId != null &&
            _session.getContact(_selectedRecipientId!) == null) {
          _selectedRecipientId = null;
        }
        final px = PixelScale.of(context);
        final size = MediaQuery.sizeOf(context);
        final landscape = size.width > size.height;
        final gap = SizedBox.square(dimension: px(3));
        final myId = _session.localUser.id;
        final unread = _session.messages
            .where((m) => !_isDismissed(m) && !m.seen && m.senderId != myId)
            .length;
        final recipient = _recipient;
        final hasUnicast = _session.activeUnicast != null;
        final peers = _session.nearbyPeers.length;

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
            _session.isSyncActive ? 'SYNC:$peers' : 'PAUSED',
            style: PixelText.caption.copyWith(
              color: _session.isSyncActive
                  ? PixelPalette.success
                  : PixelPalette.warning,
              fontWeight: FontWeight.w700,
            ),
          ),
        );

        List<Widget> triggers() {
          final canSend = _canvas.hasContent && !_isSending;
          return [
            if (landscape) recipientBtn,
            PixelPaletteButton(
              controller: _canvas,
              onPressed: () => _togglePanel('palette'),
            ),
            PixelButton(
              key: const Key('pixel_undo'),
              onPressed: _canvas.canUndo ? _canvas.undo : null,
              child: const Text('UNDO'),
            ),
            PixelButton(
              key: const Key('pixel_clear'),
              onPressed:
                  _canvas.hasContent || _canvas.canUndo ? _canvas.clear : null,
              child: const Text('CLEAR'),
            ),
            PixelButton(
              key: const Key('pixel_open_chat'),
              color: unread > 0 ? PixelPalette.accent : PixelPalette.panel,
              onPressed: () {
                if (_openPanel != 'chat') {
                  _activeChatPeerId ??= _selectedRecipientId;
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
              color: recipient != null
                  ? PixelPalette.success
                  : PixelPalette.accent,
              onPressed: canSend ? _sendSketch : null,
              child: Text(
                _isSending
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
                          controller: _canvas,
                          adaptiveOrientation: true,
                          showToolbar: false,
                          fullBleed: true,
                        ),
                      ),
                      PixelSlidePanel(
                        key: const Key('pixel_menu_panel'),
                        open: _openPanel == 'menu',
                        edge: PixelEdge.left,
                        extent:
                            landscape ? size.width * 0.42 : size.width * 0.74,
                        steps: _steps,
                        duration: _duration,
                        onDismiss: () => _togglePanel(null),
                        child: PixelBox(
                          cornerSteps: 0,
                          shadow: 3,
                          padding: const EdgeInsets.all(6),
                          child: SingleChildScrollView(
                            child: _buildMenu(px, unread),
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
                            child: PixelPaletteContent(controller: _canvas),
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
                          child: _buildRecipientSheet(px, recipient),
                        ),
                      ),
                      PixelSlidePanel(
                        key: const Key('pixel_chat_panel'),
                        open: _openPanel == 'chat',
                        edge: PixelEdge.right,
                        extent:
                            landscape ? size.width * 0.52 : size.width * 0.88,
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
                                  child: _buildInbox(
                                    active: _openPanel == 'chat',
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
                  listenable: _canvas,
                  builder: (_, __) => Padding(
                    padding: EdgeInsets.all(px(3)),
                    child: landscape
                        ? SingleChildScrollView(
                            child: IntrinsicWidth(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final t in triggers()) ...[t, gap],
                                ],
                              ),
                            ),
                          )
                        : Wrap(
                            spacing: px(2),
                            runSpacing: px(2),
                            alignment: WrapAlignment.center,
                            children: triggers(),
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMenu(PixelScale px, int unread) {
    final name = _session.localUser.user.name.trim();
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
          '${name.isEmpty ? 'Anonymous' : name} · ${_session.nearbyPeers.length} nearby',
          style: PixelText.caption,
        ),
        SizedBox(height: px(4)),
        PixelButton(
          key: const Key('pixel_menu_inbox'),
          onPressed: () => _pushPage(
            'INBOX',
            PixelEdge.right,
            (ctx) => ListenableBuilder(
              listenable: _session,
              builder: (_, __) => _buildInbox(
                active: true,
                onBeforeReply: () => Navigator.of(ctx).pop(),
              ),
            ),
          ),
          child: Text(unread > 0 ? 'INBOX ($unread)' : 'INBOX'),
        ),
        SizedBox(height: px(3)),
        PixelButton(
          key: const Key('pixel_menu_contacts'),
          onPressed: () => _pushPage(
            'CONTACTS',
            PixelEdge.right,
            (ctx) => ListenableBuilder(
              listenable: _session,
              builder: (_, __) => ListView(
                padding: EdgeInsets.fromLTRB(px(4), px(2), px(4), px(8)),
                children: [
                  AddressBookCard(
                    contacts: _session.contacts,
                    onComposeToContact: (c) {
                      Navigator.of(ctx).pop();
                      _addressContact(c);
                    },
                    onRenameContact: (c, nick) async {
                      await _session.renameContact(c.userId, nick);
                      _showToast('Updated contact');
                    },
                    onRemoveContact: (c) async {
                      await _session.removeContact(c.userId);
                      if (_selectedRecipientId == c.userId) {
                        setState(() => _selectedRecipientId = null);
                      }
                      if (_activeChatPeerId == c.userId) {
                        setState(() => _activeChatPeerId = null);
                      }
                      _showToast('Removed ${c.displayName}');
                    },
                  ),
                  SizedBox(height: px(4)),
                  NearbyPeersCard(
                    peers: _session.nearbyPeers,
                    maxHops: _session.meshConfig.maxHops,
                  ),
                ],
              ),
            ),
          ),
          child: Text('CONTACTS (${_session.contacts.length})'),
        ),
        SizedBox(height: px(3)),
        PixelButton(
          key: const Key('pixel_menu_settings'),
          onPressed: () => _pushPage(
            'SETTINGS',
            PixelEdge.bottom,
            (ctx) => ListenableBuilder(
              listenable: _session,
              builder: (_, __) => ListView(
                padding: EdgeInsets.fromLTRB(px(4), px(2), px(4), px(8)),
                children: [
                  ThisDeviceCard(
                    session: _session,
                    nameController: _nameController,
                    showSnack: _showToast,
                  ),
                  SizedBox(height: px(4)),
                  SyncSettingsCard(
                    session: _session,
                    onResetIdentity: () async {
                      final ok = await showPixelResetIdentityDialog(ctx);
                      if (!ok) return;
                      await _session.resetIdentityAndAddressBook();
                      if (!mounted) return;
                      setState(() {
                        _selectedRecipientId = _activeChatPeerId = null;
                        _dismissedIds.clear();
                        _dismissedBatchIds.clear();
                        _nameController.text = _session.localUser.user.name;
                      });
                      _showToast('Reset identity & contacts');
                    },
                  ),
                ],
              ),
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

  Widget _buildRecipientSheet(PixelScale px, ContactEntry? selected) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('SEND TARGET', style: PixelText.title),
        SizedBox(height: px(3)),
        PixelButton(
          key: const Key('pixel_pick_unicast'),
          color: selected == null ? PixelPalette.accent : PixelPalette.panel,
          onPressed: () => setState(() {
            _selectedRecipientId = null;
            _openPanel = null;
          }),
          child: Text(
            'MAIN UNICAST (${_session.nearbyPeers.length} NEARBY)',
            style: PixelText.label.copyWith(
              color: selected == null ? PixelPalette.paper : PixelPalette.ink,
            ),
          ),
        ),
        if (_session.activeUnicast != null) ...[
          SizedBox(height: px(2)),
          Row(
            children: [
              Expanded(
                child: PixelButton(
                  key: const Key('pixel_edit_unicast'),
                  onPressed: () {
                    final p = _session.activeUnicast?.drawingPayload;
                    if (p == null) return;
                    _canvas.loadPayload(p);
                    setState(() => _openPanel = null);
                    _showToast('Loaded active unicast');
                  },
                  child: const Text('EDIT INTRO', textAlign: TextAlign.center),
                ),
              ),
              SizedBox(width: px(2)),
              Expanded(
                child: PixelButton(
                  key: const Key('pixel_clear_unicast'),
                  color: PixelPalette.danger,
                  onPressed: () async {
                    await _session.clearActiveUnicast();
                    if (mounted) {
                      _showToast('Cleared active unicast');
                    }
                  },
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
        for (final c in _session.contacts) ...[
          SizedBox(height: px(2)),
          PixelButton(
            key: Key('pixel_pick_contact_${c.userId}'),
            color: selected?.userId == c.userId
                ? PixelPalette.success
                : PixelPalette.panel,
            onPressed: () => _addressContact(c),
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
