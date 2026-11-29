import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_quickstart/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Mesh Sketch Integration Tests', () {
    setUpAll(() async {
      await dotenv.load(fileName: '.env');
    });

    testWidgets('App initializes Ditto and renders PixelApp shell and settings', (
      WidgetTester tester,
    ) async {
      await app.main();
      await tester.pumpAndSettle(const Duration(seconds: 10));

      expect(find.byKey(const Key('sketch_canvas_surface')), findsOneWidget);
      expect(find.byKey(const Key('pixel_open_chat')), findsOneWidget);

      await tester.tap(find.byKey(const Key('pixel_burger')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pixel_menu_settings')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('sync_active_switch')), findsOneWidget);
    });
  });
}
