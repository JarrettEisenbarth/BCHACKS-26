import 'package:flutter/widgets.dart' show Key;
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

      expect(find.byKey(const Key('nav_home')), findsOneWidget);

      await tester.tap(find.byKey(const Key('nav_draw')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sketch_canvas_surface')), findsOneWidget);

      await tester.tap(find.byKey(const Key('nav_settings')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sync_active_switch')), findsOneWidget);
    });
  });
}
