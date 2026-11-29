import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'messenger_scope.dart';
import 'messenger_session.dart';
import 'ui/pixel_app.dart';
import 'widgets/messenger_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  runApp(const PixelApp());
}

class MeshSketchApp extends StatelessWidget {
  final MessengerSession? injectedSession;

  const MeshSketchApp({super.key, this.injectedSession});

  @override
  Widget build(BuildContext context) {
    return MessengerAppHost(
      injectedSession: injectedSession,
      home: const MeshMessengerShell(),
    );
  }
}
