import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'message.dart';
import 'messenger_session.dart';
import 'widgets/drawing_canvas.dart';
import 'widgets/drawing_preview.dart';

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

enum _InboxFilter { all, received, sent }

/// Mobile three-tab shell: Draw, Inbox, and Mesh status.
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
  late final TextEditingController _nameController;

  int _selectedTab = 0;
  bool _isSending = false;
  _InboxFilter _inboxFilter = _InboxFilter.all;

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

  int _unreadCount(List<Message> messages, String myId) => messages
      .where((m) => !m.seen && m.senderId != myId)
      .length;

  Future<void> _sendCurrentSketch() async {
    if (!_canvasController.hasStrokes || _isSending) return;
    final payload = _canvasController.toPayload();
    if (payload.isEmpty) return;

    setState(() => _isSending = true);
    try {
      await widget.session.sendSketch(payload);
      _canvasController.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sketch sent'),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not send sketch: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  Future<void> _openMessageDetail(Message message) async {
    final myId = widget.session.localUser.id;
    if (!message.seen && message.senderId != myId && message.id != null) {
      await widget.session.markMessageSeen(message.id!);
    }
    if (!mounted) return;

    final senderLabel = _resolveUserLabel(message.senderId);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * 0.68,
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
                              message.senderId == myId
                                  ? 'Sent by you'
                                  : 'From $senderLabel',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _formatTimestamp(message.timestamp),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close preview',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: DrawingPreview(
                      rawDrawing: message.drawing,
                      borderRadius: 16,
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

  String _resolveUserLabel(String userId) {
    if (userId == widget.session.localUser.id) {
      final myName = widget.session.localUser.user.name.trim();
      return myName.isEmpty ? 'You (${_shortId(userId)})' : '$myName (you)';
    }
    final peer = widget.session.usersById[userId];
    if (peer != null && peer.name.trim().isNotEmpty) {
      return peer.name.trim();
    }
    return 'Peer ${_shortId(userId)}';
  }

  static String _shortId(String id) =>
      id.length <= 8 ? id : id.substring(0, 8);

  static String _formatTimestamp(DateTime utcTime) {
    final local = utcTime.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final ss = local.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final myId = widget.session.localUser.id;
        final unread = _unreadCount(widget.session.messages, myId);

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
                _buildInboxTab(),
                _buildMeshTab(),
              ],
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedTab,
            onDestinationSelected: (index) =>
                setState(() => _selectedTab = index),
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
              const NavigationDestination(
                icon: Icon(Icons.hub_outlined),
                selectedIcon: Icon(Icons.hub_rounded),
                label: 'Mesh',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDrawTab() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.wifi_tethering_rounded,
                  size: 18,
                  color: Color(0xFF1D4ED8),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'To: Nearby mesh (open to all)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: DrawingCanvas(controller: _canvasController),
          ),
          const SizedBox(height: 10),
          ListenableBuilder(
            listenable: _canvasController,
            builder: (context, _) {
              final canSend = _canvasController.hasStrokes && !_isSending;
              return SizedBox(
                height: 48,
                child: FilledButton.icon(
                  key: const Key('send_sketch_button'),
                  onPressed: canSend ? _sendCurrentSketch : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1D4ED8),
                    disabledBackgroundColor: const Color(0xFFCBD5E1),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: _isSending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 19),
                  label: Text(
                    _isSending ? 'Sending...' : 'Send sketch',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildInboxTab() {
    final myId = widget.session.localUser.id;
    final filtered = widget.session.messages
        .where((m) => m.id == null || !_dismissedIds.contains(m.id))
        .where((m) {
      return switch (_inboxFilter) {
        _InboxFilter.all => true,
        _InboxFilter.received => m.senderId != myId,
        _InboxFilter.sent => m.senderId == myId,
      };
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: SegmentedButton<_InboxFilter>(
            segments: const [
              ButtonSegment(value: _InboxFilter.all, label: Text('All')),
              ButtonSegment(
                value: _InboxFilter.received,
                label: Text('Received'),
              ),
              ButtonSegment(value: _InboxFilter.sent, label: Text('Sent')),
            ],
            selected: {_inboxFilter},
            onSelectionChanged: (selection) =>
                setState(() => _inboxFilter = selection.first),
            showSelectedIcon: false,
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.draw_outlined,
                          size: 40,
                          color: Color(0xFF64748B),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _inboxFilter == _InboxFilter.received
                              ? 'No received sketches yet'
                              : 'No sketches yet',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Draw on the pad and tap Send sketch to test live delivery between devices.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) =>
                      _buildMessageCard(filtered[index]),
                ),
        ),
      ],
    );
  }

  Widget _buildMessageCard(Message message) {
    final myId = widget.session.localUser.id;
    final isOutgoing = message.senderId == myId;
    final isUnread = !isOutgoing && !message.seen;
    final cardId = message.id ?? '${message.senderId}-${message.timestamp.microsecondsSinceEpoch}';

    final card = Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isUnread ? const Color(0xFF1D4ED8) : const Color(0xFFCBD5E1),
          width: isUnread ? 1.5 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('message_card_$cardId'),
        onTap: () => _openMessageDetail(message),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (isUnread) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF1D4ED8),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Icon(
                    isOutgoing
                        ? Icons.north_east_rounded
                        : Icons.south_west_rounded,
                    size: 16,
                    color: isOutgoing
                        ? const Color(0xFF64748B)
                        : const Color(0xFF059669),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      isOutgoing
                          ? 'Sent by you'
                          : 'From ${_resolveUserLabel(message.senderId)}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            isUnread ? FontWeight.w700 : FontWeight.w600,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  Text(
                    _formatTimestamp(message.timestamp),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 164,
                child: DrawingPreview(
                  rawDrawing: message.drawing,
                  borderRadius: 10,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (message.id == null) return card;

    return Dismissible(
      key: Key('dismiss_message_${message.id}'),
      background: _buildDeleteBackground(Alignment.centerLeft),
      secondaryBackground: _buildDeleteBackground(Alignment.centerRight),
      onDismissed: (_) async {
        final id = message.id!;
        setState(() => _dismissedIds.add(id));
        await widget.session.deleteMessage(id);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sketch deleted'),
            duration: Duration(seconds: 2),
          ),
        );
      },
      child: card,
    );
  }

  Widget _buildDeleteBackground(Alignment alignment) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: const Color(0xFFE11D48),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
    );
  }

  Widget _buildMeshTab() {
    final user = widget.session.localUser.user;
    final peerCount = widget.session.usersById.keys
        .where((id) => id != user.id)
        .length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      children: [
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
                        decoration: InputDecoration(
                          labelText: 'Display name',
                          hintText: 'e.g. Amber Pixel',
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
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Saved display name'),
                            duration: Duration(seconds: 2),
                          ),
                        );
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
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Copied User ID'),
                            duration: Duration(seconds: 2),
                          ),
                        );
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
                          ? 'X25519 key pair active'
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
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Known peer profiles: $peerCount',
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
