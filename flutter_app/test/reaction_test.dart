import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_quickstart/message.dart';
import 'package:flutter_quickstart/ui/pixel_app.dart';
import 'package:flutter_quickstart/user.dart';

import 'support/fake_messenger_session.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'long-press reactions toggle on incoming and outgoing bubbles',
    (WidgetTester tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 900);
      addTearDown(tester.view.reset);

      final alice = await LocalUser.generate(name: 'Alice');
      final bob = await LocalUser.generate(name: 'Bob');
      final session = FakeMessengerSession(alice);
      addTearDown(session.disposeSession);
      final now = DateTime.utc(2026, 11, 28, 20);

      await session.simulateIncomingMessage(
        Message(
          id: 'incoming-1',
          senderId: bob.id,
          recipientId: alice.id,
          senderName: 'Bob',
          senderPublicKey: bob.user.publicKey,
          drawing: sampleSketch(0.1, 0.1, 0.8, 0.8).toJson(),
          timestamp: now.subtract(const Duration(minutes: 2)),
        ),
        senderProfile: bob.user,
      );
      await session.simulateIncomingMessage(
        Message(
          id: 'outgoing-1',
          senderId: alice.id,
          recipientId: bob.id,
          drawing: sampleSketch(0.2, 0.2, 0.7, 0.7).toJson(),
          timestamp: now.subtract(const Duration(minutes: 1)),
        ),
      );

      await tester.pumpWidget(PixelApp(injectedSession: session));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav_inbox')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('inbox_thread_${bob.id}')));
      await tester.pumpAndSettle();

      Future<void> pick(String bodyKey, String reactionId) async {
        final body = find.byKey(Key(bodyKey));
        await tester.ensureVisible(body);
        await tester.pumpAndSettle();
        await tester.longPress(body);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('reaction_option_$reactionId')));
        await tester.pumpAndSettle();
      }

      Message stored(String id) =>
          session.rawWireMessages.firstWhere((m) => m.id == id);

      await pick('sketch_body_incoming-1', 'heart');
      expect(stored('incoming-1').recipientReactions, contains('heart'));
      expect(stored('incoming-1').senderReactions, isEmpty);
      expect(
        find.byKey(const Key('reaction_chip_incoming-1_heart')),
        findsOneWidget,
      );

      await pick('sketch_body_incoming-1', 'star');
      expect(stored('incoming-1').recipientReactions, contains('star'));
      expect(
        find.byKey(const Key('reaction_chip_incoming-1_heart')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('reaction_chip_incoming-1_star')),
        findsOneWidget,
      );

      await pick('sketch_body_incoming-1', 'heart');
      expect(stored('incoming-1').recipientReactions, isNot(contains('heart')));
      expect(
        find.byKey(const Key('reaction_chip_incoming-1_heart')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('reaction_chip_incoming-1_star')),
        findsOneWidget,
      );

      await pick('sketch_body_outgoing-1', 'heart');
      expect(stored('outgoing-1').senderReactions, contains('heart'));
      expect(stored('outgoing-1').recipientReactions, isEmpty);
      expect(
        find.byKey(const Key('reaction_chip_outgoing-1_heart')),
        findsOneWidget,
      );
    },
  );
}
