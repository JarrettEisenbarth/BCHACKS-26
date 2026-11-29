import 'package:flutter/material.dart';

import '../address_book_store.dart';
import '../drawing_model.dart';
import '../message.dart';
import '../messenger_session.dart';
import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';
import 'draw_tab.dart';
import 'drawing_canvas.dart';
import 'inbox_tab.dart';
import 'mesh_tab.dart';

/// Pixel-styled three-tab shell: Draw, Inbox, and Mesh/Address Book.
class MeshMessengerShell extends StatefulWidget {
  final MessengerSession session;

  const MeshMessengerShell({
    super.key,
    required this.session,
  });

  @override
  State<MeshMessengerShell> createState() => _MeshMessengerShellState();
}

class _MeshMessengerShellState extends State<MeshMessengerShell> {
  final DrawingCanvasController _canvasController = DrawingCanvasController();
  final Set<String> _dismissedIds = {};
  final Set<String> _dismissedBatchIds = {};
  late final TextEditingController _nameController;

  int _selectedTab = 0;
  bool _isSending = false;
  String? _selectedRecipientId;
  String? _openChatPeerId;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.session.localUser.user.name,
    );
  }

  @override
  void dispose() {
    _canvasController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  ContactEntry? get _selectedRecipient => _selectedRecipientId == null
      ? null
      : widget.session.getContact(_selectedRecipientId!);

  bool _isDismissed(Message m) =>
      (m.id != null && _dismissedIds.contains(m.id)) ||
      (m.batchId != null && _dismissedBatchIds.contains(m.batchId));

  int _unreadCount(List<Message> messages, String myId) => messages
      .where((m) => !_isDismissed(m) && !m.seen && m.senderId != myId)
      .length;

  void _showSnack(
    String text, {
    Duration duration = const Duration(seconds: 2),
  }) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: PixelPalette.ink,
          content: Text(
            text,
            style: PixelText.body.copyWith(color: PixelPalette.paper),
          ),
          duration: duration,
        ),
      );
  }

  void _selectContactAndJumpToDraw(ContactEntry contact) {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    setState(() {
      _selectedRecipientId = contact.userId;
      _openChatPeerId = contact.userId;
      _selectedTab = 0;
    });
  }

  Future<void> _sendCurrentSketch() async {
    if (!_canvasController.hasContent || _isSending) return;
    final payload = _canvasController.toPayload();
    if (payload.isEmpty) return;
    if (payload.encodedSize > kMaxEncodedBytes) {
      _showSnack('Sketch too detailed to send over the mesh — simplify it');
      return;
    }

    final targetContact = _selectedRecipient;
    setState(() => _isSending = true);
    try {
      final result = await widget.session.sendSketch(
        payload,
        recipient: targetContact,
      );
      if (!mounted) return;

      _canvasController.clear();
      if (result.isDirect && result.directRecipient != null) {
        _showSnack(
          'Encrypted sketch sent to ${result.directRecipient!.displayName}',
        );
      } else {
        final action = result.replacedPreviousUnicast
            ? 'Main unicast updated'
            : 'Main unicast set';
        final n = result.recipientCount;
        if (n == 0) {
          _showSnack(
            '$action — broadcasting to all new peers',
            duration: const Duration(seconds: 3),
          );
        } else {
          final peerNoun = n == 1 ? 'peer' : 'peers';
          _showSnack(
            '$action — sent to $n $peerNoun & broadcasting to new peers',
            duration: const Duration(seconds: 3),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack('Could not send sketch: $e');
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  Future<void> _dismissMessage(Message message) async {
    final id = message.id;
    if (id == null) return;
    final myId = widget.session.localUser.id;
    final isOwnUnicast = message.senderId == myId && !message.encrypted;
    setState(() {
      _dismissedIds.add(id);
      if (message.senderId == myId && message.batchId != null) {
        _dismissedBatchIds.add(message.batchId!);
      }
    });
    await widget.session.deleteMessage(message);
    if (!mounted) return;
    _showSnack(isOwnUnicast ? 'Cleared active unicast' : 'Sketch deleted');
  }

  void _onContactRemoved(ContactEntry contact) {
    if (_openChatPeerId == contact.userId) {
      setState(() => _openChatPeerId = null);
    }
  }

  Future<void> _confirmResetIdentity() async {
    final confirmed = await showPixelResetIdentityDialog(context);
    if (!confirmed) return;
    await widget.session.resetIdentityAndAddressBook();
    if (!mounted) return;
    setState(() {
      _selectedRecipientId = null;
      _openChatPeerId = null;
      _dismissedIds.clear();
      _dismissedBatchIds.clear();
      _nameController.text = widget.session.localUser.user.name;
    });
    _showSnack('Assigned new device identity and cleared Address Book');
  }

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final session = widget.session;
        final unread = _unreadCount(session.messages, session.localUser.id);
        final peers = session.nearbyPeers.length;

        if (_selectedRecipientId != null &&
            session.getContact(_selectedRecipientId!) == null) {
          _selectedRecipientId = null;
        }

        return Scaffold(
          backgroundColor: PixelPalette.surface,
          body: SafeArea(
            child: DefaultTextStyle(
              style: PixelText.body,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(px(4), px(3), px(4), px(2)),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text('MESH SKETCH', style: PixelText.title),
                        ),
                        _SyncStatusPill(isActive: session.isSyncActive),
                      ],
                    ),
                  ),
                  Expanded(
                    child: IndexedStack(
                      index: _selectedTab,
                      children: [
                        DrawTab(
                          session: session,
                          canvasController: _canvasController,
                          selectedRecipient: _selectedRecipient,
                          isSending: _isSending,
                          onRecipientChanged: (contact) => setState(
                            () => _selectedRecipientId = contact?.userId,
                          ),
                          onSend: _sendCurrentSketch,
                          showSnack: _showSnack,
                        ),
                        InboxTab(
                          session: session,
                          dismissedIds: _dismissedIds,
                          dismissedBatchIds: _dismissedBatchIds,
                          isActiveTab: _selectedTab == 1,
                          activeChatPeerId: _openChatPeerId,
                          onActiveChatChanged: (peerId) =>
                              setState(() => _openChatPeerId = peerId),
                          onReplyToContact: _selectContactAndJumpToDraw,
                          onDismissMessage: _dismissMessage,
                        ),
                        MeshTab(
                          session: session,
                          nameController: _nameController,
                          onComposeToContact: _selectContactAndJumpToDraw,
                          onContactRemoved: _onContactRemoved,
                          onResetIdentity: _confirmResetIdentity,
                          showSnack: _showSnack,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(px(4), px(2), px(4), px(3)),
              child: Row(
                children: [
                  Expanded(
                    child: _PixelTabButton(
                      label: 'Draw',
                      selected: _selectedTab == 0,
                      onTap: () {
                        ScaffoldMessenger.of(context).removeCurrentSnackBar();
                        setState(() => _selectedTab = 0);
                      },
                    ),
                  ),
                  SizedBox(width: px(2)),
                  Expanded(
                    child: _PixelTabButton(
                      label: 'Inbox',
                      badgeKey: const Key('inbox_unread_badge'),
                      badgeCount: unread,
                      badgeColor: PixelPalette.accent,
                      selected: _selectedTab == 1,
                      onTap: () {
                        ScaffoldMessenger.of(context).removeCurrentSnackBar();
                        setState(() => _selectedTab = 1);
                      },
                    ),
                  ),
                  SizedBox(width: px(2)),
                  Expanded(
                    child: _PixelTabButton(
                      label: 'Mesh',
                      badgeCount: peers,
                      badgeColor: PixelPalette.success,
                      selected: _selectedTab == 2,
                      onTap: () {
                        ScaffoldMessenger.of(context).removeCurrentSnackBar();
                        setState(() => _selectedTab = 2);
                      },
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
}

class _PixelTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final int badgeCount;
  final Color badgeColor;
  final Key? badgeKey;
  final VoidCallback onTap;

  const _PixelTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
    this.badgeColor = PixelPalette.accent,
    this.badgeKey,
  });

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: PixelBox(
        pressed: selected,
        color: selected ? PixelPalette.ink : PixelPalette.panel,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: PixelText.label.copyWith(
                color: selected ? PixelPalette.paper : PixelPalette.ink,
              ),
            ),
            if (badgeCount > 0) ...[
              SizedBox(width: px(2)),
              PixelBox(
                key: badgeKey,
                shadow: 0,
                cornerSteps: 0,
                color: badgeColor,
                borderColor: badgeColor,
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0),
                child: Text(
                  '$badgeCount',
                  style: PixelText.caption.copyWith(
                    color: PixelPalette.paper,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ] else if (badgeKey != null)
              SizedBox.shrink(key: badgeKey),
          ],
        ),
      ),
    );
  }
}

class _SyncStatusPill extends StatelessWidget {
  final bool isActive;

  const _SyncStatusPill({required this.isActive});

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    final color = isActive ? PixelPalette.success : PixelPalette.warning;
    return PixelBox(
      shadow: 0,
      borderColor: color,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ColoredBox(
            color: color,
            child: SizedBox.square(dimension: px(5)),
          ),
          SizedBox(width: px(2)),
          Text(
            isActive ? 'SYNCING' : 'PAUSED',
            style: PixelText.caption.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
