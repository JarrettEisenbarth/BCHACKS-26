import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'messenger_scope.dart';
import 'messenger_session.dart';
import 'ui/pixel_app.dart';
import 'ui/pixel_theme.dart';
import 'widgets/messenger_shell.dart';

void _registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    final dogica =
        await rootBundle.loadString('assets/fonts/licenses/dogica_license.txt');
    yield LicenseEntryWithLineBreaks(const ['Dogica'], dogica);

    final redaction =
        await rootBundle.loadString('assets/fonts/licenses/redaction_ofl.txt');
    yield LicenseEntryWithLineBreaks(const ['Redaction 50'], redaction);

    yield const LicenseEntryWithLineBreaks(
      ['Minecraft'],
      'Minecraft font by Craftron Gaming (listed as 100% Free on DaFont).',
    );
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _registerFontLicenses();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: PictoPalette.background,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    ),
  );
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
