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

    testWidgets('App initializes Ditto and renders Draw, Inbox, and Mesh tabs', (
      WidgetTester tester,
    ) async {
      await app.main();
      await tester.pumpAndSettle(const Duration(seconds: 10));

      expect(find.text('Mesh Sketch'), findsOneWidget);
      expect(find.text('Draw'), findsOneWidget);
      expect(find.text('Inbox'), findsOneWidget);
      expect(find.text('Mesh'), findsOneWidget);

      await tester.tap(find.text('Mesh'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('sync_active_switch')), findsOneWidget);
    });
  });
}
