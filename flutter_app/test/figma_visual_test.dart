import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_quickstart/message.dart';
import 'package:flutter_quickstart/ui/pixel_app.dart';
import 'package:flutter_quickstart/user.dart';

import 'widget_test.dart' show FakeMessengerSession, sampleSketch;

const _runVisual = bool.fromEnvironment('RUN_FIGMA_VISUAL');
const _outDir = String.fromEnvironment('VISUAL_OUT_DIR');

Future<void> _loadBundledFont(String family, String assetPath) async {
  final bytes = File(assetPath).readAsBytesSync();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

Future<void> _captureScreen(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String filename,
) async {
  await tester.runAsync(() async {
    final boundary =
        boundaryKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_outDir/$filename').writeAsBytesSync(byteData!.buffer.asUint8List());
  });
}

void main() {
  testWidgets(
    'render Home, Draw, and Inbox at 393x852 for Figma comparison',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(393, 852);
      addTearDown(tester.view.reset);

      await _loadBundledFont('Dogica', 'assets/fonts/dogica.ttf');
      await _loadBundledFont('Minecraft', 'assets/fonts/Minecraft.ttf');
      await _loadBundledFont(
        'Redaction50',
        'assets/fonts/Redaction50-Regular.ttf',
      );

      final alice = await LocalUser.generate(name: 'Alice');
      final bob = await LocalUser.generate(name: 'Bob');
      final session = FakeMessengerSession(alice);
      addTearDown(session.disposeSession);

      for (var i = 1; i <= 3; i++) {
        await session.simulateIncomingMessage(
          Message(
            id: 'vis-$i',
            senderId: bob.id,
            recipientId: alice.id,
            senderName: 'Bob',
            senderPublicKey: bob.user.publicKey,
            drawing: sampleSketch(0.15, 0.2, 0.85, 0.75, inkIndex: i).toJson(),
          ),
        );
      }

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: PixelApp(injectedSession: session),
        ),
      );
      await tester.runAsync(() async {
        await precacheImage(
          const AssetImage('assets/figma/camera_dot.png'),
          tester.element(find.byType(PixelApp)),
        );
      });
      await tester.pumpAndSettle();
      await _captureScreen(tester, key, 'rendered_home.png');

      await tester.tap(find.byKey(const Key('home_draw')));
      await tester.pumpAndSettle();
      await _captureScreen(tester, key, 'rendered_draw.png');

      await tester.tap(find.byKey(const Key('nav_inbox')));
      await tester.pumpAndSettle();
      await _captureScreen(tester, key, 'rendered_inbox.png');
    },
    skip: !_runVisual,
  );
}
