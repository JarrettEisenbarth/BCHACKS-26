import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_quickstart/drawing_model.dart';
import 'package:flutter_quickstart/main.dart';
import 'package:flutter_quickstart/message.dart';
import 'package:flutter_quickstart/messenger_session.dart';
import 'package:flutter_quickstart/user.dart';
import 'package:flutter_quickstart/widgets/drawing_canvas.dart';

class FakeMessengerSession extends ChangeNotifier implements MessengerSession {
  LocalUser _localUser;
  bool _syncActive = true;
  final List<Message> _messages = [];
  final Map<String, User> _usersById = {};

  FakeMessengerSession(this._localUser);

  @override
  LocalUser get localUser => _localUser;

  @override
  String get databaseId => 'test-db-0001';

  @override
  bool get isSyncActive => _syncActive;

  @override
  List<Message> get messages => List.unmodifiable(_messages);

  @override
  Map<String, User> get usersById => Map.unmodifiable(_usersById);

  void simulateIncomingMessage(Message message, {User? senderProfile}) {
    if (senderProfile != null) {
      _usersById[senderProfile.id] = senderProfile;
    }
    _messages.insert(0, message);
    notifyListeners();
  }

  @override
  void setSyncActive(bool active) {
    _syncActive = active;
    notifyListeners();
  }

  @override
  Future<void> updateDisplayName(String name) async {
    _localUser = LocalUser(
      user: _localUser.user.copyWith(name: name.trim()),
      keyPair: _localUser.keyPair,
    );
    notifyListeners();
  }

  @override
  Future<Message> sendSketch(DrawingPayload payload) async {
    final msg = Message(
      id: generateId(),
      senderId: _localUser.id,
      drawing: payload.toJson(),
    );
    _messages.insert(0, msg);
    notifyListeners();
    return msg;
  }

  @override
  Future<void> markMessageSeen(String messageId) async {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx != -1) {
      _messages[idx] = _messages[idx].copyWith(seen: true);
      notifyListeners();
    }
  }

  @override
  Future<void> deleteMessage(String messageId) async {
    _messages.removeWhere((m) => m.id == messageId);
    notifyListeners();
  }

  @override
  Future<void> disposeSession() async {}
}

void main() {
  group('DrawingCanvas widget', () {
    testWidgets('records finger drags, supports undo and clear', (
      WidgetTester tester,
    ) async {
      final controller = DrawingCanvasController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              height: 400,
              child: DrawingCanvas(controller: controller),
            ),
          ),
        ),
      );

      expect(find.text('Draw with your finger'), findsOneWidget);
      expect(controller.hasStrokes, isFalse);

      // Draw first stroke by dragging across the canvas surface.
      await tester.drag(
        find.byKey(const Key('sketch_canvas_surface')),
        const Offset(90, 60),
      );
      await tester.pump();

      expect(controller.strokes.length, 1);
      expect(find.text('Draw with your finger'), findsNothing);

      // Select second ink swatch and tap a dot.
      await tester.tap(find.byKey(const Key('ink_swatch_2')));
      await tester.pump();
      await tester.tapAt(
        tester.getCenter(find.byKey(const Key('sketch_canvas_surface'))),
      );
      await tester.pump();

      expect(controller.strokes.length, 2);

      // Undo removes the dot stroke.
      await tester.tap(find.byKey(const Key('canvas_undo_button')));
      await tester.pump();
      expect(controller.strokes.length, 1);

      // Clear wipes remaining strokes.
      await tester.tap(find.byKey(const Key('canvas_clear_button')));
      await tester.pump();
      expect(controller.strokes, isEmpty);
      expect(find.text('Draw with your finger'), findsOneWidget);
    });
  });

  group('MeshMessengerShell end-to-end UI flow', () {
    testWidgets('draws, sends, displays unread inbox sketches, marks seen, and deletes',
        (WidgetTester tester) async {
      final alice = await LocalUser.generate(name: 'Alice');
      final bob = await LocalUser.generate(name: 'Bob');
      final session = FakeMessengerSession(alice);

      await tester.pumpWidget(MeshSketchApp(injectedSession: session));
      await tester.pumpAndSettle();

      // Starts on Draw tab with Send button disabled until user draws.
      final sendBtnFinder = find.byKey(const Key('send_sketch_button'));
      expect(tester.widget<FilledButton>(sendBtnFinder).onPressed, isNull);

      // Draw a stroke and send it.
      await tester.drag(
        find.byKey(const Key('sketch_canvas_surface')),
        const Offset(120, 80),
      );
      await tester.pump();
      expect(tester.widget<FilledButton>(sendBtnFinder).onPressed, isNotNull);

      await tester.tap(sendBtnFinder);
      await tester.pumpAndSettle();

      expect(session.messages.length, 1);
      expect(find.text('Sketch sent'), findsOneWidget);

      // Simulate an incoming sketch from Bob.
      final incoming = Message(
        id: 'msg-from-bob-1',
        senderId: bob.id,
        drawing: const DrawingPayload(
          strokes: [
            DrawingStroke(
              colorValue: 0xFFE11D48,
              strokeWidth: 0.02,
              points: [DrawingPoint(0.2, 0.2), DrawingPoint(0.8, 0.8)],
            ),
          ],
        ).toJson(),
      );
      session.simulateIncomingMessage(incoming, senderProfile: bob.user);
      await tester.pump();

      // Unread badge shows 1 on Inbox tab.
      expect(find.text('1'), findsOneWidget);

      // Navigate to Inbox tab.
      await tester.tap(find.text('Inbox'));
      await tester.pumpAndSettle();

      expect(find.text('From Bob'), findsOneWidget);
      expect(find.text('Sent by you'), findsOneWidget);

      // Tapping Bob's message opens preview sheet and marks it seen.
      await tester.tap(find.byKey(const Key('message_card_msg-from-bob-1')));
      await tester.pumpAndSettle();

      expect(
        session.messages.firstWhere((m) => m.id == 'msg-from-bob-1').seen,
        isTrue,
      );

      // Close modal preview sheet.
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      // Swipe to delete Bob's message.
      await tester.drag(
        find.byKey(const Key('dismiss_message_msg-from-bob-1')),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('From Bob'), findsNothing);

      // Navigate to Mesh tab and update display name + sync toggle.
      await tester.tap(find.text('Mesh'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('display_name_field')),
        'Alice Mobile',
      );
      await tester.tap(find.byKey(const Key('save_name_button')));
      await tester.pumpAndSettle();
      expect(session.localUser.user.name, 'Alice Mobile');

      await tester.tap(find.byKey(const Key('sync_active_switch')));
      await tester.pumpAndSettle();
      expect(session.isSyncActive, isFalse);
      expect(find.text('Paused'), findsOneWidget);
    });
  });
}
