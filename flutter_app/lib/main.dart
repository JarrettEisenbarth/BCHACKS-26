import 'package:ditto_live/ditto_live.dart' show ConnectionType;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'active_unicast_store.dart';
import 'address_book_store.dart';
import 'mesh_peer_resolver.dart';
import 'message.dart';
import 'messenger_session.dart';
import 'widgets/address_book_tab.dart';
import 'widgets/drawing_canvas.dart';
import 'widgets/drawing_preview.dart';
import 'widgets/inbox_tab.dart';
import 'widgets/recipient_selector.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  runApp(const MeshSketchApp());
}

ThemeData buildMeshSketchTheme() {
  const seed = Color(0xFF1D4ED8);
  final scheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: Brightness.light,
    surface: const Color(0xFFEEF2F6),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFEEF2F6),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFFEEF2F6),
      foregroundColor: Color(0xFF0F172A),
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: Color(0xFF0F172A),
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: const Color(0xFF1D4ED8).withValues(alpha: 0.12),
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF0F172A),
        ),
      ),
    ),
  );
}

class MeshSketchApp extends StatefulWidget {
  final MessengerSession? injectedSession;

  const MeshSketchApp({super.key, this.injectedSession});

  @override
  State<MeshSketchApp> createState() => _MeshSketchAppState();
}

class _MeshSketchAppState extends State<MeshSketchApp> {
  MessengerSession? _session;
  Object? _initError;

  @override
  void initState() {
    super.initState();
    if (widget.injectedSession != null) {
      _session = widget.injectedSession;
    } else {
      _boot();
    }
  }

  Future<void> _boot() async {
    try {
      final session = await DittoMessengerSession.open();
      if (!mounted) {
        await session.disposeSession();
        return;
      }
      setState(() => _session = session);
    } catch (e) {
      if (!mounted) return;
      setState(() => _initError = e);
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
    return MaterialApp(
      title: 'Mesh Sketch',
      debugShowCheckedModeBanner: false,
      theme: buildMeshSketchTheme(),
      home: _buildHome(),
    );
  }

  Widget _buildHome() {
    if (_initError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mesh Sketch')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 40,
                  color: Color(0xFFE11D48),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Could not initialize Ditto',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Check flutter_app/.env for DITTO_DATABASE_ID, '
                  'DITTO_DEVELOPMENT_TOKEN, and DITTO_SERVER_URL.\n\n$_initError',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF475569),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final session = _session;
    if (session == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mesh Sketch')),
        body: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text(
                'Starting mesh radio and local store...',
                style: TextStyle(color: Color(0xFF475569)),
              ),
            ],
          ),
        ),
      );
    }

    return MeshMessengerShell(session: session);
  }
}

/// Mobile three-tab shell: Draw, Inbox, and Mesh/Address Book.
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
      _selectedTab = 0;
    });
  }

  Future<void> _sendCurrentSketch() async {
    if (!_canvasController.hasStrokes || _isSending) return;
    final payload = _canvasController.toPayload();
    if (payload.isEmpty) return;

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
      _dismissedIds.clear();
      _dismissedBatchIds.clear();
      _nameController.text = widget.session.localUser.user.name;
    });
    _showSnack('Assigned new device identity and cleared Address Book');
  }

  String _describeMessageHeader(Message message) {
    final myId = widget.session.localUser.id;
    if (message.senderId == myId) {
      if (!message.encrypted) {
        final count = widget.session.activeUnicast?.deliveredCount ?? 0;
        if (count == 0) {
          return 'Active unicast · waiting for peers';
        }
        final peerNoun = count == 1 ? 'peer' : 'peers';
        return 'Active unicast · $count $peerNoun reached';
      }
      if (message.recipientId != null) {
        return 'Sent to ${_resolveUserLabel(message.recipientId!)}';
      }
      return 'Sent by you';
    }
    final savedContact = widget.session.getContact(message.senderId);
    if (savedContact != null) {
      return 'From ${savedContact.displayName}';
    }
    final inlineName = message.senderName?.trim();
    if (inlineName != null && inlineName.isNotEmpty) {
      return 'From $inlineName';
    }
    return 'From ${_resolveUserLabel(message.senderId)}';
  }

  String _resolveUserLabel(String userId) {
    if (userId == widget.session.localUser.id) {
      final myName = widget.session.localUser.user.name.trim();
      return myName.isEmpty ? 'You (${_shortId(userId)})' : '$myName (you)';
    }
    final contact = widget.session.getContact(userId);
    if (contact != null) {
      return contact.displayName;
    }
    final peer = widget.session.usersById[userId];
    if (peer != null && peer.name.trim().isNotEmpty) {
      return peer.name.trim();
    }
    for (final nearby in widget.session.nearbyPeers) {
      if (nearby.userId == userId && nearby.name.trim().isNotEmpty) {
        return nearby.name.trim();
      }
    }
    return 'Peer ${_shortId(userId)}';
  }

  static String _shortId(String id) =>
      id.length <= 8 ? id : id.substring(0, 8);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final myId = widget.session.localUser.id;
        final unread = _unreadCount(widget.session.messages, myId);

        if (_selectedRecipientId != null &&
            widget.session.getContact(_selectedRecipientId!) == null) {
          _selectedRecipientId = null;
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Mesh Sketch'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: _SyncStatusPill(isActive: widget.session.isSyncActive),
              ),
            ],
          ),
          body: SafeArea(
            child: IndexedStack(
              index: _selectedTab,
              children: [
                _buildDrawTab(),
                InboxTab(
                  session: widget.session,
                  dismissedIds: _dismissedIds,
                  dismissedBatchIds: _dismissedBatchIds,
                  describeHeader: _describeMessageHeader,
                  onReplyToContact: _selectContactAndJumpToDraw,
                  onDismissMessage: (message) async {
                    final id = message.id;
                    if (id == null) return;
                    final isOwnUnicast =
                        message.senderId == myId && !message.encrypted;
                    setState(() {
                      _dismissedIds.add(id);
                      if (message.senderId == myId && message.batchId != null) {
                        _dismissedBatchIds.add(message.batchId!);
                      }
                    });
                    await widget.session.deleteMessage(message);
                    if (!mounted) return;
                    _showSnack(
                      isOwnUnicast ? 'Cleared active unicast' : 'Sketch deleted',
                    );
                  },
                ),
                _buildMeshTab(),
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
                icon: Badge(
                  isLabelVisible: widget.session.nearbyPeers.isNotEmpty,
                  backgroundColor: const Color(0xFF059669),
                  label: Text('${widget.session.nearbyPeers.length}'),
                  child: const Icon(Icons.hub_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: widget.session.nearbyPeers.isNotEmpty,
                  backgroundColor: const Color(0xFF059669),
                  label: Text('${widget.session.nearbyPeers.length}'),
                  child: const Icon(Icons.hub_rounded),
                ),
                label: 'Mesh',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDrawTab() {
    final activeRecipient = _selectedRecipient;
    final activeUnicast = widget.session.activeUnicast;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: RecipientSelector(
                  selectedRecipient: activeRecipient,
                  contacts: widget.session.contacts,
                  nearbyPeerCount: widget.session.nearbyPeers.length,
                  maxHops: widget.session.meshConfig.maxHops,
                  isDevCloudEnabled: widget.session.includeCloudPeersForDev,
                  hasActiveUnicast: activeUnicast != null,
                  onChanged: (contact) =>
                      setState(() => _selectedRecipientId = contact?.userId),
                ),
              ),
              const SizedBox(width: 8),
              ListenableBuilder(
                listenable: _canvasController,
                builder: (context, _) {
                  final canSend = _canvasController.hasStrokes && !_isSending;
                  final buttonLabel = _isSending
                      ? 'Sending'
                      : activeRecipient != null
                          ? 'Send'
                          : activeUnicast != null
                              ? 'Replace'
                              : 'Send';
                  return SizedBox(
                    height: 40,
                    child: FilledButton.icon(
                      key: const Key('send_sketch_button'),
                      onPressed: canSend ? _sendCurrentSketch : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: activeRecipient != null
                            ? const Color(0xFF059669)
                            : const Color(0xFF1D4ED8),
                        disabledBackgroundColor: const Color(0xFFCBD5E1),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: _isSending
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              activeRecipient != null
                                  ? Icons.lock_rounded
                                  : activeUnicast != null
                                      ? Icons.published_with_changes_rounded
                                      : Icons.wifi_tethering_rounded,
                              size: 16,
                            ),
                      label: Text(
                        buttonLabel,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          if (activeRecipient == null && activeUnicast != null) ...[
            const SizedBox(height: 8),
            _ActiveUnicastBanner(
              activeUnicast: activeUnicast,
              onLoadIntoCanvas: () {
                final payload = activeUnicast.drawingPayload;
                if (payload == null) return;
                _canvasController.loadPayload(payload);
                _showSnack('Loaded active unicast onto canvas');
              },
              onClear: () async {
                await widget.session.clearActiveUnicast();
                if (!mounted) return;
                _showSnack('Cleared active unicast');
              },
            ),
          ],
          const SizedBox(height: 10),
          Expanded(
            child: DrawingCanvas(controller: _canvasController),
          ),
        ],
      ),
    );
  }

  Widget _buildMeshTab() {
    final user = widget.session.localUser.user;
    final nearbyPeers = widget.session.nearbyPeers;
    final meshConfig = widget.session.meshConfig;

    return ListView(
      key: const Key('mesh_scroll_view'),
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      children: [
        AddressBookCard(
          contacts: widget.session.contacts,
          onComposeToContact: _selectContactAndJumpToDraw,
          onRenameContact: (contact, nickname) async {
            await widget.session.renameContact(contact.userId, nickname);
            if (!mounted) return;
            _showSnack('Updated contact');
          },
          onRemoveContact: (contact) async {
            await widget.session.removeContact(contact.userId);
            if (!mounted) return;
            _showSnack('Removed ${contact.displayName}');
          },
        ),
        const SizedBox(height: 12),
        Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFFCBD5E1)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Nearby mesh peers (≤ ${meshConfig.maxHops} hops)',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    Text(
                      '${nearbyPeers.length} active',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: nearbyPeers.isNotEmpty
                            ? const Color(0xFF059669)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (nearbyPeers.isEmpty)
                  const Text(
                    'No peers discovered in mesh range yet. Open the app on a second device with Bluetooth or Wi-Fi enabled.',
                    style: TextStyle(
                      fontSize: 13,
                      color: Color(0xFF64748B),
                    ),
                  )
                else
                  for (var i = 0; i < nearbyPeers.length; i++) ...[
                    if (i > 0) const Divider(height: 16),
                    _NearbyPeerRow(peer: nearbyPeers[i]),
                  ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFFCBD5E1)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'This device',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('display_name_field'),
                        controller: _nameController,
                        textInputAction: TextInputAction.done,
                        maxLength: MeshPeerResolver.maxDisplayNameChars,
                        decoration: InputDecoration(
                          labelText: 'Display name',
                          hintText: 'e.g. Amber Pixel',
                          counterText: '',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('save_name_button'),
                      onPressed: () async {
                        await widget.session.updateDisplayName(
                          _nameController.text,
                        );
                        if (!mounted) return;
                        FocusScope.of(context).unfocus();
                        _showSnack('Saved display name');
                      },
                      child: const Text('Save name'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'User ID',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 2),
                          SelectableText(
                            user.id,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy User ID',
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: user.id));
                        if (!mounted) return;
                        _showSnack('Copied User ID');
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      user.publicKey != null
                          ? Icons.verified_user_outlined
                          : Icons.warning_amber_rounded,
                      size: 16,
                      color: user.publicKey != null
                          ? const Color(0xFF059669)
                          : const Color(0xFFD97706),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      user.publicKey != null
                          ? 'X25519 key pair advertised in Presence'
                          : 'Missing public key',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFFCBD5E1)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                key: const Key('sync_active_switch'),
                title: const Text(
                  'Sync Active',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
                subtitle: Text(
                  widget.session.isSyncActive
                      ? 'Syncing drawings with peers'
                      : 'Radio sync paused',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
                value: widget.session.isSyncActive,
                onChanged: widget.session.setSyncActive,
              ),
              if (meshConfig.devAllowCloudPeers) ...[
                const Divider(height: 1),
                SwitchListTile(
                  key: const Key('dev_cloud_peers_switch'),
                  title: const Text(
                    'Include Cloud Peers (Dev Only)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  subtitle: const Text(
                    'Fallback for emulators without BLE or LAN P2P',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  value: widget.session.includeCloudPeersForDev,
                  onChanged: widget.session.setIncludeCloudPeersForDev,
                ),
              ],
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Max nearby unicast hops: ${meshConfig.maxHops}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Database ID: ${widget.session.databaseId}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const Key('reset_identity_button'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFE11D48),
                        side: const BorderSide(color: Color(0xFFFDA4AF)),
                      ),
                      onPressed: _confirmResetIdentity,
                      icon: const Icon(Icons.restart_alt_rounded, size: 18),
                      label: const Text('Reset identity & Address Book'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActiveUnicastBanner extends StatelessWidget {
  final ActiveUnicast activeUnicast;
  final VoidCallback onLoadIntoCanvas;
  final VoidCallback onClear;

  const _ActiveUnicastBanner({
    required this.activeUnicast,
    required this.onLoadIntoCanvas,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final delivered = activeUnicast.deliveredCount;
    final peerNoun = delivered == 1 ? 'peer' : 'peers';
    final statusText = delivered == 0
        ? 'Waiting for new peers in mesh range'
        : 'Sent to $delivered $peerNoun · auto-broadcasts to new peers';

    return Material(
      key: const Key('active_unicast_banner'),
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: const Color(0xFF1D4ED8).withValues(alpha: 0.30),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: DrawingPreview(
                rawDrawing: activeUnicast.drawing,
                borderRadius: 8,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Active main unicast',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1D4ED8),
                    ),
                  ),
                  Text(
                    statusText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF475569),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              key: const Key('edit_active_unicast_button'),
              tooltip: 'Load onto canvas to edit',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              onPressed: onLoadIntoCanvas,
              icon: const Icon(
                Icons.edit_outlined,
                size: 18,
                color: Color(0xFF1D4ED8),
              ),
            ),
            IconButton(
              key: const Key('clear_active_unicast_button'),
              tooltip: 'Stop broadcasting unicast',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              onPressed: onClear,
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: Color(0xFFE11D48),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NearbyPeerRow extends StatelessWidget {
  final DiscoveredMeshPeer peer;

  const _NearbyPeerRow({required this.peer});

  static String _transportLabel(ConnectionType type) => switch (type) {
        ConnectionType.bluetooth => 'BLE',
        ConnectionType.p2pWifi => 'P2P Wi-Fi',
        ConnectionType.accessPoint => 'LAN',
        ConnectionType.webSocket => 'WebSocket',
        ConnectionType.multicast => 'Multicast',
      };

  @override
  Widget build(BuildContext context) {
    final transports = peer.connectionTypes.map(_transportLabel).join(', ');
    final subtitleParts = <String>[
      if (peer.deviceName.trim().isNotEmpty) peer.deviceName.trim(),
      if (transports.isNotEmpty) transports,
    ];

    return Row(
      children: [
        const Icon(
          Icons.smartphone_rounded,
          size: 18,
          color: Color(0xFF1D4ED8),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                peer.displayLabel,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                ),
              ),
              if (subtitleParts.isNotEmpty)
                Text(
                  subtitleParts.join(' · '),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: peer.isCloudFallback
                ? const Color(0xFFD97706).withValues(alpha: 0.14)
                : const Color(0xFF1D4ED8).withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            peer.hopBadgeLabel,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: peer.isCloudFallback
                  ? const Color(0xFFB45309)
                  : const Color(0xFF1D4ED8),
            ),
          ),
        ),
      ],
    );
  }
}

class _SyncStatusPill extends StatelessWidget {
  final bool isActive;

  const _SyncStatusPill({required this.isActive});

  @override
  Widget build(BuildContext context) {
    final color =
        isActive ? const Color(0xFF059669) : const Color(0xFFD97706);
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
