import 'dart:convert';

import 'package:ditto_live/ditto_live.dart' show ConnectionType;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_quickstart/drawing_model.dart';
import 'package:flutter_quickstart/mesh_config.dart';
import 'package:flutter_quickstart/mesh_peer_resolver.dart';
import 'package:flutter_quickstart/message.dart';
import 'package:flutter_quickstart/ui/pixel_app.dart';
import 'package:flutter_quickstart/user.dart';
import 'package:flutter_quickstart/widgets/drawing_canvas.dart';

import 'widget_test.dart' show FakeMessengerSession, sampleSketch;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('PixelApp genuine functionality', () {
    testWidgets(
      'sets main unicast from canvas, broadcasts to nearby peers, and edits/clears active intro',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(420, 900);
        addTearDown(tester.view.reset);

        final alice = await LocalUser.generate(name: 'Alice');
        final bob = await LocalUser.generate(name: 'Bob');
        final session = FakeMessengerSession(
          alice,
          meshConfig: const MeshConfig(maxHops: 3, devAllowCloudPeers: false),
        );
        addTearDown(session.disposeSession);

        await tester.pumpWidget(PixelApp(injectedSession: session));
        await tester.pumpAndSettle();

        expect(find.text('MESH · 0'), findsOneWidget);

        await tester.drag(
          find.byKey(const Key('sketch_canvas_surface')),
          const Offset(90, 70),
        );
        await tester.pump();

        await tester.tap(find.byKey(const Key('pixel_send')));
        await tester.pumpAndSettle();

        expect(session.activeUnicast, isNotNull);
        expect(
          find.text('Broadcast set — broadcasting to all new peers'),
          findsOneWidget,
        );
        expect(find.text('BROADCAST · 0'), findsOneWidget);

        await session.setNearbyP2pPeers([
          DiscoveredMeshPeer(
            userId: bob.id,
            name: 'Bob',
            publicKey: bob.user.publicKey,
            deviceName: 'Pixel 9',
            hopCount: 1,
            connectionTypes: const {ConnectionType.bluetooth},
          ),
        ]);
        await tester.pumpAndSettle();

        expect(session.rawWireMessages.length, 1);
        expect(find.text('BROADCAST · 1'), findsOneWidget);
        expect(find.text('SYNC:1'), findsOneWidget);

        await tester.tap(find.byKey(const Key('pixel_recipient_button')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('pixel_edit_unicast')));
        await tester.pumpAndSettle();
        expect(
            tester
                .widget<DrawingCanvas>(find.byType(DrawingCanvas))
                .controller
                .hasContent,
            isTrue);

        await tester.tap(find.byKey(const Key('pixel_recipient_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('pixel_clear_unicast')));
        await tester.pumpAndSettle();

        expect(session.activeUnicast, isNull);
        expect(find.text('MESH · 1'), findsOneWidget);

        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'opens slide-out chat drawer, marks messages seen, replies with E2EE sketch, and decrypts incoming E2EE',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(420, 900);
        addTearDown(tester.view.reset);

        final alice = await LocalUser.generate(name: 'Alice');
        final bob = await LocalUser.generate(name: 'Bob');
        final relay = await LocalUser.generate(name: 'Relay');
        final session = FakeMessengerSession(
          alice,
          meshConfig: const MeshConfig(maxHops: 3, devAllowCloudPeers: false),
        );
        addTearDown(session.disposeSession);

        await tester.pumpWidget(PixelApp(injectedSession: session));
        await tester.pumpAndSettle();

        await session.simulateIncomingMessage(
          Message(
            id: 'bob-intro-1',
            senderId: bob.id,
            recipientId: alice.id,
            senderName: 'Bob',
            senderPublicKey: bob.user.publicKey,
            drawing: sampleSketch(0.1, 0.1, 0.8, 0.8, inkIndex: 2).toJson(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('CHAT (1)'), findsOneWidget);

        await tester.tap(find.byKey(const Key('pixel_open_chat')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(Key('chat_thread_${bob.id}')).first);
        await tester.pumpAndSettle();

        expect(find.byKey(Key('chat_header_title_${bob.id}')), findsOneWidget);
        expect(
          find.byKey(const Key('badge_nearby_bob-intro-1')),
          findsOneWidget,
        );
        expect(find.text('CHAT (1)'), findsNothing);

        await tester.tap(find.byKey(const Key('reply_message_bob-intro-1')));
        await tester.pumpAndSettle();
        expect(find.text('TO: Bob'), findsOneWidget);

        await tester.drag(
          find.byKey(const Key('sketch_canvas_surface')),
          const Offset(100, 60),
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('pixel_send')));
        await tester.pumpAndSettle();

        expect(find.text('Encrypted sketch sent to Bob'), findsOneWidget);
        final sentMsg = session.rawWireMessages.first;
        expect(sentMsg.encrypted, isTrue);
        expect(jsonEncode(sentMsg.toJson()), isNot(contains('"rle"')));
        expect(
          DrawingPayload.tryParse(
            await sentMsg.decryptDrawing(bob),
          )?.isNotEmpty,
          isTrue,
        );
        await expectLater(
          () => sentMsg.decryptDrawing(relay),
          throwsException,
        );

        final bobE2ee = await Message.createEncrypted(
          id: 'bob-e2ee-2',
          sender: bob,
          recipient: alice.user,
          drawing: sampleSketch(0.2, 0.2, 0.7, 0.7, inkIndex: 4).toJson(),
        );
        await session.simulateIncomingMessage(bobE2ee);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('pixel_open_chat')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('badge_encrypted_bob-e2ee-2')),
          findsOneWidget,
        );

        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'burger menu pushes pixel-styled Inbox, Contacts, and Settings pages via PixelSlideRoute',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(420, 900);
        addTearDown(tester.view.reset);

        final alice = await LocalUser.generate(name: 'Alice');
        final bob = await LocalUser.generate(name: 'Bob');
        final session = FakeMessengerSession(alice);
        addTearDown(session.disposeSession);

        await session.simulateIncomingMessage(
          Message(
            id: 'bob-intro',
            senderId: bob.id,
            recipientId: alice.id,
            senderName: 'Bob',
            senderPublicKey: bob.user.publicKey,
            drawing: sampleSketch(0.1, 0.2, 0.7, 0.8).toJson(),
          ),
        );

        await tester.pumpWidget(PixelApp(injectedSession: session));
        await tester.pumpAndSettle();

        // 1. Contacts page -> rename Bob in pixel dialog.
        await tester.tap(find.byKey(const Key('pixel_burger')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('pixel_menu_contacts')));
        await tester.pumpAndSettle();

        expect(find.text('ADDRESS BOOK'), findsOneWidget);
        await tester.tap(find.byKey(Key('rename_contact_${bob.id}')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('contact_nickname_field')),
          'Bobby',
        );
        await tester.tap(find.byKey(const Key('save_nickname_button')));
        await tester.pumpAndSettle();
        expect(session.getContact(bob.id)?.displayName, 'Bobby');

        await tester.tap(find.byKey(const Key('pixel_page_back')));
        await tester.pumpAndSettle();

        // 2. Settings page -> update display name, toggle sync, reset identity.
        await tester.tap(find.byKey(const Key('pixel_burger')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('pixel_menu_settings')));
        await tester.pumpAndSettle();

        expect(find.text('THIS DEVICE'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('display_name_field')),
          'Alice Pixel',
        );
        await tester.tap(find.byKey(const Key('save_name_button')));
        await tester.pumpAndSettle();
        expect(session.localUser.user.name, 'Alice Pixel');

        await tester.tap(find.byKey(const Key('sync_active_switch')));
        await tester.pump();
        expect(session.isSyncActive, isFalse);

        final oldId = session.localUser.id;
        await tester.tap(find.byKey(const Key('reset_identity_button')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('confirm_reset_identity_button')),
        );
        await tester.pumpAndSettle();

        expect(session.localUser.id, isNot(equals(oldId)));
        expect(session.contacts, isEmpty);

        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
      },
    );
  });
}
