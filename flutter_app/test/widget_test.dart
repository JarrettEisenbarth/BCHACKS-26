import 'dart:convert';

import 'package:ditto_live/ditto_live.dart' show ConnectionType;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_quickstart/address_book_store.dart';
import 'package:flutter_quickstart/drawing_model.dart';
import 'package:flutter_quickstart/main.dart';
import 'package:flutter_quickstart/mesh_config.dart';
import 'package:flutter_quickstart/mesh_peer_resolver.dart';
import 'package:flutter_quickstart/message.dart';
import 'package:flutter_quickstart/messenger_session.dart';
import 'package:flutter_quickstart/user.dart';
import 'package:flutter_quickstart/widgets/drawing_canvas.dart';

class FakeMessengerSession extends ChangeNotifier implements MessengerSession {
  LocalUser _localUser;
  bool _syncActive = true;
  final MeshConfig _meshConfig;
  final AddressBookStore _addressBookStore;
  bool _includeCloudPeersForDev;
  List<DiscoveredMeshPeer> _p2pPeers;
  final List<DiscoveredMeshPeer> _cloudPeers;
  final List<Message> _rawMessages = [];
  final Map<String, User> _usersById = {};
  final Map<String, Future<Object>> _decryptCache = {};

  FakeMessengerSession(
    this._localUser, {
    MeshConfig meshConfig = const MeshConfig(maxHops: 3),
    AddressBookStore? addressBookStore,
    List<DiscoveredMeshPeer> p2pPeers = const [],
    List<DiscoveredMeshPeer> cloudPeers = const [],
  })  : _meshConfig = meshConfig,
        _addressBookStore = addressBookStore ?? AddressBookStore(),
        _includeCloudPeersForDev = meshConfig.devAllowCloudPeers,
        _p2pPeers = p2pPeers,
        _cloudPeers = cloudPeers {
    _addressBookStore.addListener(notifyListeners);
  }

  @override
  LocalUser get localUser => _localUser;

  @override
  String get databaseId => 'test-db-0001';

  @override
  bool get isSyncActive => _syncActive;

  @override
  MeshConfig get meshConfig => _meshConfig;

  @override
  bool get includeCloudPeersForDev =>
      _meshConfig.devAllowCloudPeers && _includeCloudPeersForDev;

  @override
  List<DiscoveredMeshPeer> get nearbyPeers {
    if (!_syncActive) return const [];
    return [
      ..._p2pPeers,
      if (includeCloudPeersForDev) ..._cloudPeers,
    ];
  }

  @override
  List<ContactEntry> get contacts => _addressBookStore.contacts;

  @override
  ContactEntry? getContact(String userId) => _addressBookStore.getContact(userId);

  List<Message> get rawWireMessages => List.unmodifiable(_rawMessages);

  @override
  List<Message> get messages => DittoMessengerSession.collapseOutgoingBatches(
        _rawMessages,
        localUserId: _localUser.id,
      );

  @override
  Map<String, User> get usersById => Map.unmodifiable(_usersById);

  @override
  Future<Object> resolveDrawingPayload(Message message) {
    if (!message.encrypted) {
      return SynchronousFuture<Object>(message.drawing);
    }
    final key = message.id ?? '${message.timestamp.microsecondsSinceEpoch}';
    return _decryptCache.putIfAbsent(key, () {
      final peerId = message.senderId == _localUser.id
          ? message.recipientId
          : message.senderId;
      final peer = peerId != null ? getContact(peerId)?.toUser() : null;
      return message.decryptDrawing(_localUser, peer: peer);
    });
  }

  void setNearbyP2pPeers(List<DiscoveredMeshPeer> peers) {
    _p2pPeers = peers;
    notifyListeners();
  }

  Future<void> simulateIncomingMessage(
    Message message, {
    User? senderProfile,
  }) async {
    if (senderProfile != null) {
      _usersById[senderProfile.id] = senderProfile;
    }
    _rawMessages.insert(0, message);
    await _addressBookStore.enrollFromMessages(
      _rawMessages,
      localUserId: _localUser.id,
      knownUsersById: _usersById,
    );
    notifyListeners();
  }

  @override
  void setSyncActive(bool active) {
    _syncActive = active;
    notifyListeners();
  }

  @override
  void setIncludeCloudPeersForDev(bool enabled) {
    if (!_meshConfig.devAllowCloudPeers) return;
    _includeCloudPeersForDev = enabled;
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
  Future<void> renameContact(String userId, String? nickname) =>
      _addressBookStore.setNickname(userId, nickname);

  @override
  Future<void> removeContact(String userId) =>
      _addressBookStore.removeContact(userId);

  @override
  Future<void> resetIdentityAndAddressBook() async {
    await _addressBookStore.clear();
    _decryptCache.clear();
    _rawMessages.clear();
    _localUser = await LocalUser.generate();
    notifyListeners();
  }

  @override
  Future<SendSketchResult> sendSketch(
    DrawingPayload payload, {
    ContactEntry? recipient,
  }) async {
    if (recipient != null) {
      final msg = await Message.createEncrypted(
        id: generateId(),
        sender: _localUser,
        recipient: recipient.toUser(),
        drawing: payload.toJson(),
      );
      _rawMessages.insert(0, msg);
      notifyListeners();
      return SendSketchResult([msg], directRecipient: recipient);
    }

    final targets = nearbyPeers;
    if (targets.isEmpty) {
      return const SendSketchResult([]);
    }
    final batchId = targets.length > 1 ? generateId() : null;
    final sent = <Message>[];
    for (final peer in targets) {
      final msg = Message(
        id: generateId(),
        senderId: _localUser.id,
        recipientId: peer.userId,
        drawing: payload.toJson(),
        encrypted: false,
        senderName: _localUser.user.name,
        senderPublicKey: _localUser.user.publicKey,
        batchId: batchId,
      );
      _rawMessages.insert(0, msg);
      sent.add(msg);
    }
    notifyListeners();
    return SendSketchResult(sent);
  }

  @override
  Future<void> markMessageSeen(String messageId) async {
    final idx = _rawMessages.indexWhere((m) => m.id == messageId);
    if (idx != -1) {
      _rawMessages[idx] = _rawMessages[idx].copyWith(seen: true);
      notifyListeners();
    }
  }

  @override
  Future<void> deleteMessage(Message message) async {
    if (message.senderId == _localUser.id && message.batchId != null) {
      _rawMessages.removeWhere((m) => m.batchId == message.batchId);
    } else {
      _rawMessages.removeWhere((m) => m.id == message.id);
    }
    notifyListeners();
  }

  @override
  Future<void> disposeSession() async {
    _addressBookStore.removeListener(notifyListeners);
    _addressBookStore.dispose();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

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

      await tester.drag(
        find.byKey(const Key('sketch_canvas_surface')),
        const Offset(90, 60),
      );
      await tester.pump();

      expect(controller.strokes.length, 1);
      expect(find.text('Draw with your finger'), findsNothing);

      await tester.tap(find.byKey(const Key('ink_swatch_2')));
      await tester.pump();
      await tester.tapAt(
        tester.getCenter(find.byKey(const Key('sketch_canvas_surface'))),
      );
      await tester.pump();

      expect(controller.strokes.length, 2);

      await tester.tap(find.byKey(const Key('canvas_undo_button')));
      await tester.pump();
      expect(controller.strokes.length, 1);

      await tester.tap(find.byKey(const Key('canvas_clear_button')));
      await tester.pump();
      expect(controller.strokes, isEmpty);
      expect(find.text('Draw with your finger'), findsOneWidget);
    });
  });

  group('Stage 4 end-to-end encrypted forwarding, Reply & Mesh controls', () {
    testWidgets(
      'auto-enrolls peer from nearby unicast, replies with E2EE ciphertext, decrypts in Inbox, and resets identity',
      (WidgetTester tester) async {
        final alice = await LocalUser.generate(name: 'Alice');
        final bob = await LocalUser.generate(name: 'Bob');
        final charlieRelay = await LocalUser.generate(name: 'Charlie Relay');
        final session = FakeMessengerSession(
          alice,
          meshConfig: const MeshConfig(maxHops: 3, devAllowCloudPeers: false),
        );
        addTearDown(session.disposeSession);

        await tester.pumpWidget(MeshSketchApp(injectedSession: session));
        await tester.pumpAndSettle();

        // 1. Bob sends nearby plaintext unicast -> Alice auto-adds Bob to Address Book.
        await session.simulateIncomingMessage(
          Message(
            id: 'msg-bob-unicast-1',
            senderId: bob.id,
            recipientId: alice.id,
            senderName: 'Bob',
            senderPublicKey: bob.user.publicKey,
            drawing: const DrawingPayload(
              strokes: [
                DrawingStroke(
                  colorValue: 0xFF1D4ED8,
                  strokeWidth: 0.016,
                  points: [DrawingPoint(0.1, 0.1), DrawingPoint(0.9, 0.9)],
                ),
              ],
            ).toJson(),
          ),
        );
        await tester.pumpAndSettle();

        expect(session.contacts.length, 1);

        // 2. Open Inbox -> verify Nearby badge and tap one-tap Reply to Bob!
        await tester.tap(find.text('Inbox'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('badge_nearby_msg-bob-unicast-1')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const Key('reply_message_msg-bob-unicast-1')),
        );
        await tester.pumpAndSettle();

        // Switched straight to Draw tab addressed to Bob!
        expect(find.text('To: Bob'), findsOneWidget);

        // 3. Draw private response and tap Send (with 0 nearby peers — forwards across mesh!).
        await tester.drag(
          find.byKey(const Key('sketch_canvas_surface')),
          const Offset(100, 60),
        );
        await tester.pump();

        await tester.tap(find.byKey(const Key('send_sketch_button')));
        await tester.pumpAndSettle();

        expect(find.text('Encrypted sketch sent to Bob'), findsOneWidget);

        // Verify wire message is end-to-end encrypted for Bob ONLY:
        final sentE2ee = session.rawWireMessages.first;
        expect(sentE2ee.encrypted, isTrue);
        expect(sentE2ee.recipientId, bob.id);
        expect(jsonEncode(sentE2ee.toJson()), isNot(contains('"strokes"')));

        // Bob can decrypt it; intermediate relay Charlie cannot!
        final bobDecrypted = await sentE2ee.decryptDrawing(bob);
        expect(DrawingPayload.tryParse(bobDecrypted)?.strokes.length, 1);
        await expectLater(
          () => sentE2ee.decryptDrawing(charlieRelay),
          throwsException,
        );

        // 4. Bob sends an E2EE reply back to Alice -> renders decrypted with Encrypted badge!
        final bobEncryptedReply = await Message.createEncrypted(
          id: 'msg-bob-e2ee-2',
          sender: bob,
          recipient: alice.user,
          drawing: const DrawingPayload(
            strokes: [
              DrawingStroke(
                colorValue: 0xFF059669,
                strokeWidth: 0.02,
                points: [DrawingPoint(0.3, 0.3), DrawingPoint(0.7, 0.7)],
              ),
            ],
          ).toJson(),
        );
        await session.simulateIncomingMessage(bobEncryptedReply);

        await tester.tap(find.text('Inbox'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('badge_encrypted_msg-bob-e2ee-2')),
          findsOneWidget,
        );
        expect(
          find.text('Could not decrypt sketch for this device'),
          findsNothing,
        );

        // 4b. Hostile/tampered encrypted message displays graceful error card instead of crashing!
        await session.simulateIncomingMessage(
          Message(
            id: 'msg-tampered-3',
            senderId: bob.id,
            recipientId: alice.id,
            encrypted: true,
            drawing: const {
              'v': 1,
              'alg': 'x25519-chacha20-poly1305',
              'senderPublicKey': 12345,
            },
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Could not decrypt sketch for this device'),
          findsOneWidget,
        );

        // 5. Reset identity & Address Book from Mesh tab -> new UUID + empty contacts!
        final previousId = session.localUser.id;
        await tester.tap(find.text('Mesh'));
        await tester.pumpAndSettle();

        final resetBtn = find.byKey(const Key('reset_identity_button'));
        await tester.ensureVisible(resetBtn);
        await tester.pumpAndSettle();
        await tester.tap(resetBtn);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('confirm_reset_identity_button')));
        await tester.pumpAndSettle();

        expect(session.localUser.id, isNot(equals(previousId)));
        expect(session.contacts, isEmpty);
      },
    );

    testWidgets(
      'preserves drawing when 0 peers are nearby, then fans out plaintext unicasts to reachable peers',
      (WidgetTester tester) async {
        final alice = await LocalUser.generate(name: 'Alice');
        final bob = await LocalUser.generate(name: 'Bob');
        final charlie = await LocalUser.generate(name: 'Charlie');
        final session = FakeMessengerSession(
          alice,
          meshConfig: const MeshConfig(maxHops: 3, devAllowCloudPeers: false),
        );
        addTearDown(session.disposeSession);

        await tester.pumpWidget(MeshSketchApp(injectedSession: session));
        await tester.pumpAndSettle();

        await tester.drag(
          find.byKey(const Key('sketch_canvas_surface')),
          const Offset(120, 80),
        );
        await tester.pump();

        final sendBtnFinder = find.byKey(const Key('send_sketch_button'));
        await tester.tap(sendBtnFinder);
        await tester.pumpAndSettle();

        expect(session.rawWireMessages, isEmpty);
        expect(find.textContaining('No nearby mesh peers'), findsOneWidget);

        session.setNearbyP2pPeers([
          DiscoveredMeshPeer(
            userId: bob.id,
            name: 'Bob',
            publicKey: bob.user.publicKey,
            deviceName: 'Pixel 9',
            hopCount: 1,
            connectionTypes: const {ConnectionType.bluetooth},
          ),
          DiscoveredMeshPeer(
            userId: charlie.id,
            name: 'Charlie',
            publicKey: charlie.user.publicKey,
            deviceName: 'iPhone 16',
            hopCount: 2,
            connectionTypes: const {ConnectionType.p2pWifi},
          ),
        ]);
        await tester.pumpAndSettle();

        await tester.tap(sendBtnFinder);
        await tester.pumpAndSettle();

        expect(session.rawWireMessages.length, 2);
        expect(
          session.rawWireMessages.every((m) => !m.encrypted),
          isTrue,
        );
        expect(session.messages.length, 1);
      },
    );

    testWidgets('exposes Dev Cloud toggle only when DEV_ALLOW_CLOUD_PEERS=true',
        (WidgetTester tester) async {
      final alice = await LocalUser.generate(name: 'Alice');
      final cloudPeer = await LocalUser.generate(name: 'Emulator Bob');
      final session = FakeMessengerSession(
        alice,
        meshConfig: const MeshConfig(maxHops: 2, devAllowCloudPeers: true),
        cloudPeers: [
          DiscoveredMeshPeer(
            userId: cloudPeer.id,
            name: 'Emulator Bob',
            publicKey: cloudPeer.user.publicKey,
            hopCount: null,
            isCloudFallback: true,
          ),
        ],
      );
      addTearDown(session.disposeSession);

      await tester.pumpWidget(MeshSketchApp(injectedSession: session));
      await tester.pumpAndSettle();

      expect(find.text('Dev cloud'), findsOneWidget);

      await tester.tap(find.text('Mesh'));
      await tester.pumpAndSettle();

      final devSwitch = find.byKey(const Key('dev_cloud_peers_switch'));
      await tester.ensureVisible(devSwitch);
      await tester.pumpAndSettle();
      await tester.tap(devSwitch);
      await tester.pumpAndSettle();

      expect(session.includeCloudPeersForDev, isFalse);
      expect(session.nearbyPeers, isEmpty);
    });
  });
}
