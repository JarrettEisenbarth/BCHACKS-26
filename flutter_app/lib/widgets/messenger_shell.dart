import 'package:flutter/material.dart';

import '../address_book_store.dart';
import '../drawing_model.dart';
import '../message.dart';
import '../messenger_session.dart';
import 'draw_tab.dart';
import 'drawing_canvas.dart';
import 'inbox_tab.dart';
import 'mesh_tab.dart';

/// Mobile three-tab shell: Draw, Inbox, and Mesh/Address Book.
///
/// Owns cross-tab UI state (selected tab, recipient, open chat, dismissed
/// messages, canvas) and the actions that touch more than one tab.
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
          content: Text(text),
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset local identity?'),
        content: const Text(
          'Generates a new User ID and X25519 key pair and clears your local Address Book.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_reset_identity_button'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE11D48),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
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
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final session = widget.session;
        final unread = _unreadCount(session.messages, session.localUser.id);

        if (_selectedRecipientId != null &&
            session.getContact(_selectedRecipientId!) == null) {
          _selectedRecipientId = null;
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Mesh Sketch'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: _SyncStatusPill(isActive: session.isSyncActive),
              ),
            ],
          ),
          body: SafeArea(
            child: IndexedStack(
              index: _selectedTab,
              children: [
                DrawTab(
                  session: session,
                  canvasController: _canvasController,
                  selectedRecipient: _selectedRecipient,
                  isSending: _isSending,
                  onRecipientChanged: (contact) =>
                      setState(() => _selectedRecipientId = contact?.userId),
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
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedTab,
            onDestinationSelected: (index) {
              ScaffoldMessenger.of(context).removeCurrentSnackBar();
              setState(() => _selectedTab = index);
            },
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.gesture_rounded),
                label: 'Draw',
              ),
              NavigationDestination(
                icon: Badge(
                  key: const Key('inbox_unread_badge'),
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(Icons.inbox_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(Icons.inbox_rounded),
                ),
                label: 'Inbox',
              ),
              NavigationDestination(
                icon: _peerCountBadge(Icons.hub_outlined),
                selectedIcon: _peerCountBadge(Icons.hub_rounded),
                label: 'Mesh',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _peerCountBadge(IconData icon) {
    final peers = widget.session.nearbyPeers;
    return Badge(
      isLabelVisible: peers.isNotEmpty,
      backgroundColor: const Color(0xFF059669),
      label: Text('${peers.length}'),
      child: Icon(icon),
    );
  }
}

class _SyncStatusPill extends StatelessWidget {
  final bool isActive;

  const _SyncStatusPill({required this.isActive});

  @override
  Widget build(BuildContext context) {
    final color = isActive ? const Color(0xFF059669) : const Color(0xFFD97706);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            isActive ? 'Syncing' : 'Paused',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
