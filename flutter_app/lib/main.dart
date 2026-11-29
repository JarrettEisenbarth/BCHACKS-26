import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'messenger_session.dart';
import 'theme.dart';
import 'widgets/messenger_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  runApp(const MeshSketchApp());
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
