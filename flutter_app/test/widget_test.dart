import 'dart:convert';

import 'package:ditto_live/ditto_live.dart' show ConnectionType;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_quickstart/active_unicast_store.dart';
import 'package:flutter_quickstart/address_book_store.dart';
import 'package:flutter_quickstart/drawing_model.dart';
import 'package:flutter_quickstart/main.dart';
import 'package:flutter_quickstart/mesh_config.dart';
import 'package:flutter_quickstart/mesh_peer_resolver.dart';
import 'package:flutter_quickstart/message.dart';
import 'package:flutter_quickstart/message_timestamp_formatter.dart';
import 'package:flutter_quickstart/messenger_session.dart';
import 'package:flutter_quickstart/user.dart';
import 'package:flutter_quickstart/widgets/drawing_canvas.dart';

/// Bitmap sketch with one diagonal line between normalized points.
DrawingPayload sampleSketch(double x0, double y0, double x1, double y1,
    {int inkIndex = 2}) {
  final payload = DrawingPayload.blank(palette: kBitmapPalette);
  stampSegment(
    payload.pixels,
    payload.width,
    payload.height,
    x0: x0 * kBitmapWidth,
    y0: y0 * kBitmapHeight,
    x1: x1 * kBitmapWidth,
    y1: y1 * kBitmapHeight,
    diameter: 6,
    index: inkIndex,
  );
  return payload;
}

class FakeMessengerSession extends ChangeNotifier implements MessengerSession {
  LocalUser _localUser;
  bool _syncActive = true;
  final MeshConfig _meshConfig;
  final AddressBookStore _addressBookStore;
  final ActiveUnicastStore _activeUnicastStore;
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
    ActiveUnicastStore? activeUnicastStore,
    List<DiscoveredMeshPeer> p2pPeers = const [],
    List<DiscoveredMeshPeer> cloudPeers = const [],
  })  : _meshConfig = meshConfig,
        _addressBookStore = addressBookStore ?? AddressBookStore(),
        _activeUnicastStore = activeUnicastStore ?? ActiveUnicastStore(),
        _includeCloudPeersForDev = meshConfig.devAllowCloudPeers,
        _p2pPeers = p2pPeers,
        _cloudPeers = cloudPeers {
    _addressBookStore.addListener(notifyListeners);
    _activeUnicastStore.addListener(notifyListeners);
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
  ContactEntry? getContact(String userId) =>
      _addressBookStore.getContact(userId);

  List<Message> get rawWireMessages => List.unmodifiable(
        _rawMessages.where((m) => !m.deleted),
      );

  @override
  ActiveUnicast? get activeUnicast => _activeUnicastStore.activeUnicast;

  @override
  List<Message> get messages {
    final sorted = List<Message>.of(_rawMessages)
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return DittoMessengerSession.buildDisplayMessages(
      sorted,
      localUser: _localUser.user,
      activeUnicast: _activeUnicastStore.activeUnicast,
    );
  }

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

  Future<List<Message>> _broadcastActiveUnicastToNewPeers() async {
    if (!_syncActive) return const [];
    final active = _activeUnicastStore.activeUnicast;
    if (active == null) return const [];

    final targets = active.selectUndeliveredPeers(
      nearbyPeers,
      localUserId: _localUser.id,
    );
    if (targets.isEmpty) return const [];

    final sent = <Message>[];
    final deliveredIds = <String>[];
    final now = DateTime.now().toUtc();

    for (final peer in targets) {
      final msg = Message(
        id: generateId(),
        senderId: _localUser.id,
        recipientId: peer.userId,
        drawing: active.drawing,
        encrypted: false,
        timestamp: now,
        senderName: _localUser.user.name,
        senderPublicKey: _localUser.user.publicKey,
        batchId: active.batchId,
      );
      _rawMessages.insert(0, msg);
      sent.add(msg);
      deliveredIds.add(peer.userId);
    }
    await _activeUnicastStore.markPeersDelivered(active.batchId, deliveredIds);
    notifyListeners();
    return sent;
  }

  Future<void> setNearbyP2pPeers(List<DiscoveredMeshPeer> peers) async {
    _p2pPeers = peers;
    await _broadcastActiveUnicastToNewPeers();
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
    if (active) {
      _broadcastActiveUnicastToNewPeers();
    }
  }

  @override
  void setIncludeCloudPeersForDev(bool enabled) {
    if (!_meshConfig.devAllowCloudPeers) return;
    _includeCloudPeersForDev = enabled;
    notifyListeners();
    if (enabled) {
      _broadcastActiveUnicastToNewPeers();
    }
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

  void _retireOutgoingUnicasts() {
    for (var i = 0; i < _rawMessages.length; i++) {
      final m = _rawMessages[i];
      if (!m.deleted && !m.encrypted && m.senderId == _localUser.id) {
        _rawMessages[i] = m.copyWith(deleted: true);
      }
    }
  }

  @override
  Future<void> resetIdentityAndAddressBook() async {
    _retireOutgoingUnicasts();
    await _activeUnicastStore.clear();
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

    final hadPrevious = _activeUnicastStore.hasActiveUnicast;
    _retireOutgoingUnicasts();
    final active = await _activeUnicastStore.setUnicast(
      drawing: payload.toJson(),
    );
    final sent = await _broadcastActiveUnicastToNewPeers();
    notifyListeners();
    return SendSketchResult(
      sent,
      activeUnicast: _activeUnicastStore.activeUnicast ?? active,
      replacedPreviousUnicast: hadPrevious,
    );
  }

  @override
  Future<void> clearActiveUnicast() async {
    _retireOutgoingUnicasts();
    await _activeUnicastStore.clear();
    notifyListeners();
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
    if (message.senderId == _localUser.id && !message.encrypted) {
      await clearActiveUnicast();
      return;
    }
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
    _activeUnicastStore.removeListener(notifyListeners);
    _addressBookStore.dispose();
    _activeUnicastStore.dispose();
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
      expect(controller.hasContent, isFalse);

      await tester.drag(
        find.byKey(const Key('sketch_canvas_surface')),
        const Offset(90, 60),
      );
      await tester.pump();

      expect(controller.strokeCount, 1);
      expect(find.text('Draw with your finger'), findsNothing);

      await tester.tap(find.byKey(const Key('ink_swatch_2')));
      await tester.pump();
      await tester.tapAt(
        tester.getCenter(find.byKey(const Key('sketch_canvas_surface'))),
      );
      await tester.pump();

      expect(controller.strokeCount, 2);

      await tester.tap(find.byKey(const Key('canvas_undo_button')));
      await tester.pump();
      expect(controller.strokeCount, 1);

      await tester.tap(find.byKey(const Key('canvas_clear_button')));
      await tester.pump();
      expect(controller.strokeCount, 0);
      expect(controller.hasContent, isFalse);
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
            drawing: sampleSketch(0.1, 0.1, 0.9, 0.9, inkIndex: 2).toJson(),
          ),
        );
        await tester.pumpAndSettle();

        expect(session.contacts.length, 1);

        // 2. Open Inbox -> tap Bob's individual chat, verify Nearby badge & reply!
        await tester.tap(find.text('Inbox'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(Key('chat_thread_${bob.id}')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(Key('chat_thread_${bob.id}')));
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
        expect(jsonEncode(sentE2ee.toJson()), isNot(contains('"rle"')));

        // Bob can decrypt it; intermediate relay Charlie cannot!
        final bobDecrypted = await sentE2ee.decryptDrawing(bob);
        expect(DrawingPayload.tryParse(bobDecrypted)?.isNotEmpty, isTrue);
        await expectLater(
          () => sentE2ee.decryptDrawing(charlieRelay),
          throwsException,
        );

        // 4. Bob sends an E2EE reply back to Alice -> renders decrypted with Encrypted badge!
        final bobEncryptedReply = await Message.createEncrypted(
          id: 'msg-bob-e2ee-2',
          sender: bob,
          recipient: alice.user,
          drawing: sampleSketch(0.3, 0.3, 0.7, 0.7, inkIndex: 4).toJson(),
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

        await tester
            .tap(find.byKey(const Key('confirm_reset_identity_button')));
        await tester.pumpAndSettle();

        expect(session.localUser.id, isNot(equals(previousId)));
        expect(session.contacts, isEmpty);
      },
    );

    testWidgets(
      'sets one main unicast, auto-broadcasts to all newly discovered peers without duplicates, and replaces previous unicast when changed',
      (WidgetTester tester) async {
        final alice = await LocalUser.generate(name: 'Alice');
        final bob = await LocalUser.generate(name: 'Bob');
        final charlie = await LocalUser.generate(name: 'Charlie');
        final dana = await LocalUser.generate(name: 'Dana');
        final eve = await LocalUser.generate(name: 'Eve');
        final session = FakeMessengerSession(
          alice,
          meshConfig: const MeshConfig(maxHops: 3, devAllowCloudPeers: false),
        );
        addTearDown(session.disposeSession);

        await tester.pumpWidget(MeshSketchApp(injectedSession: session));
        await tester.pumpAndSettle();

        // 1. Set first main unicast with 0 peers nearby -> succeeds as an introduction!
        await tester.drag(
          find.byKey(const Key('sketch_canvas_surface')),
          const Offset(120, 80),
        );
        await tester.pump();

        final sendBtnFinder = find.byKey(const Key('send_sketch_button'));
        await tester.tap(sendBtnFinder);
        await tester.pumpAndSettle();

        expect(session.activeUnicast, isNotNull);
        final firstBatchId = session.activeUnicast!.batchId;
        expect(session.rawWireMessages, isEmpty);
        expect(find.byKey(const Key('active_unicast_banner')), findsOneWidget);
        expect(
          find.textContaining(
              'Main unicast set — broadcasting to all new peers'),
          findsOneWidget,
        );
        expect(session.messages.length, 1);

        // 2. Bob and Charlie come into range -> both automatically receive Unicasts!
        final bobPeer = DiscoveredMeshPeer(
          userId: bob.id,
          name: 'Bob',
          publicKey: bob.user.publicKey,
          deviceName: 'Pixel 9',
          hopCount: 1,
          connectionTypes: const {ConnectionType.bluetooth},
        );
        final charliePeer = DiscoveredMeshPeer(
          userId: charlie.id,
          name: 'Charlie',
          publicKey: charlie.user.publicKey,
          deviceName: 'iPhone 16',
          hopCount: 2,
          connectionTypes: const {ConnectionType.p2pWifi},
        );
        await session.setNearbyP2pPeers([bobPeer, charliePeer]);
        await tester.pumpAndSettle();

        expect(session.rawWireMessages.length, 2);
        expect(
          session.rawWireMessages.map((m) => m.recipientId).toSet(),
          equals({bob.id, charlie.id}),
        );
        expect(session.activeUnicast!.deliveredCount, 2);

        // 3. Dana arrives later while Bob stays in range -> ONLY Dana gets a new copy!
        final danaPeer = DiscoveredMeshPeer(
          userId: dana.id,
          name: 'Dana',
          publicKey: dana.user.publicKey,
          deviceName: 'Pixel 10',
          hopCount: 1,
          connectionTypes: const {ConnectionType.bluetooth},
        );
        await session.setNearbyP2pPeers([bobPeer, danaPeer]);
        await tester.pumpAndSettle();

        expect(session.rawWireMessages.length, 3);
        expect(
          session.rawWireMessages.map((m) => m.recipientId).toSet(),
          equals({bob.id, charlie.id, dana.id}),
        );
        expect(session.messages.length, 1);

        // 4. Alice draws a new sketch & taps Replace -> old unicast retired, only 1 main unicast exists!
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('ink_swatch_2')));
        await tester.pump();
        await tester.drag(
          find.byKey(const Key('sketch_canvas_surface')),
          const Offset(90, 50),
        );
        await tester.pump();

        expect(find.text('Replace'), findsOneWidget);
        await tester.tap(sendBtnFinder);
        await tester.pumpAndSettle();

        final secondBatchId = session.activeUnicast!.batchId;
        expect(secondBatchId, isNot(equals(firstBatchId)));
        // Only the new batch's wire messages are live (sent to currently-nearby Bob & Dana).
        expect(session.rawWireMessages.length, 2);
        expect(
          session.rawWireMessages.every((m) => m.batchId == secondBatchId),
          isTrue,
        );
        expect(session.messages.length, 1);
        expect(session.messages.single.id, secondBatchId);

        // 5. Eve arrives later -> receives ONLY the updated main unicast!
        final evePeer = DiscoveredMeshPeer(
          userId: eve.id,
          name: 'Eve',
          publicKey: eve.user.publicKey,
          deviceName: 'iPad',
          hopCount: 1,
          connectionTypes: const {ConnectionType.accessPoint},
        );
        await session.setNearbyP2pPeers([bobPeer, danaPeer, evePeer]);
        await tester.pumpAndSettle();

        expect(session.rawWireMessages.length, 3);
        expect(
          session.rawWireMessages
              .where((m) => m.recipientId == eve.id)
              .single
              .batchId,
          equals(secondBatchId),
        );

        // 6. Edit loads the bitmap onto canvas; Clear stops broadcasting and clears Inbox card.
        await tester.tap(find.byKey(const Key('edit_active_unicast_button')));
        await tester.pumpAndSettle();
        expect(find.text('Draw with your finger'), findsNothing);

        await tester.tap(find.byKey(const Key('clear_active_unicast_button')));
        await tester.pumpAndSettle();
        expect(session.activeUnicast, isNull);
        expect(find.byKey(const Key('active_unicast_banner')), findsNothing);
        expect(session.messages, isEmpty);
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

    testWidgets(
      'separates peer messages into individual chats and renders Discord-style timestamps',
      (WidgetTester tester) async {
        final alice = await LocalUser.generate(name: 'Alice');
        final bob = await LocalUser.generate(name: 'Bob');
        final charlie = await LocalUser.generate(name: 'Charlie');
        final dana = await LocalUser.generate(name: 'Dana');
        final session = FakeMessengerSession(
          alice,
          meshConfig: const MeshConfig(maxHops: 3, devAllowCloudPeers: false),
        );
        addTearDown(session.disposeSession);

        final sketch = sampleSketch(0.15, 0.15, 0.85, 0.85, inkIndex: 2);

        final nowUtc = DateTime.now().toUtc();
        final twoMinsAgo =
            nowUtc.subtract(const Duration(minutes: 2, seconds: 10));
        final oneDayAgo = nowUtc.subtract(const Duration(hours: 26));
        final threeDaysAgo = nowUtc.subtract(const Duration(days: 3));
        final expectedActualTimestamp =
            MessageTimestampFormatter.formatActualTimestamp(threeDaysAgo);

        await session.simulateIncomingMessage(
          Message(
            id: 'msg-dana-old',
            senderId: dana.id,
            recipientId: alice.id,
            senderName: 'Dana',
            senderPublicKey: dana.user.publicKey,
            drawing: sketch.toJson(),
            timestamp: threeDaysAgo,
          ),
        );
        await session.simulateIncomingMessage(
          Message(
            id: 'msg-charlie-day',
            senderId: charlie.id,
            recipientId: alice.id,
            senderName: 'Charlie',
            senderPublicKey: charlie.user.publicKey,
            drawing: sketch.toJson(),
            timestamp: oneDayAgo,
          ),
        );
        await session.simulateIncomingMessage(
          Message(
            id: 'msg-bob-recent',
            senderId: bob.id,
            recipientId: alice.id,
            senderName: 'Bob',
            senderPublicKey: bob.user.publicKey,
            drawing: sketch.toJson(),
            timestamp: twoMinsAgo,
          ),
        );

        await tester.pumpWidget(MeshSketchApp(injectedSession: session));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Inbox'));
        await tester.pumpAndSettle();

        // Root Inbox shows 3 separate peer chats, NOT raw message cards mixed together.
        expect(find.text('Direct Chats (3)'), findsOneWidget);
        expect(find.byKey(Key('chat_thread_${bob.id}')), findsOneWidget);
        expect(find.byKey(Key('chat_thread_${charlie.id}')), findsOneWidget);
        expect(find.byKey(Key('chat_thread_${dana.id}')), findsOneWidget);
        expect(
            find.byKey(const Key('message_card_msg-bob-recent')), findsNothing);
        expect(find.byKey(const Key('message_card_msg-charlie-day')),
            findsNothing);

        // Discord-style timestamps on chat rows: 2 mins ago -> 1 day ago -> actual timestamp.
        expect(
          tester.widget<Text>(find.byKey(Key('chat_timestamp_${bob.id}'))).data,
          '2 mins ago',
        );
        expect(
          tester
              .widget<Text>(find.byKey(Key('chat_timestamp_${charlie.id}')))
              .data,
          '1 day ago',
        );
        expect(
          tester
              .widget<Text>(find.byKey(Key('chat_timestamp_${dana.id}')))
              .data,
          expectedActualTimestamp,
        );

        // Open Bob's individual chat -> only Bob's conversation appears.
        await tester.tap(find.byKey(Key('chat_thread_${bob.id}')));
        await tester.pumpAndSettle();

        expect(find.byKey(Key('chat_header_title_${bob.id}')), findsOneWidget);
        expect(find.byKey(const Key('message_card_msg-bob-recent')),
            findsOneWidget);
        expect(find.byKey(const Key('message_card_msg-charlie-day')),
            findsNothing);
        expect(
            find.byKey(const Key('message_card_msg-dana-old')), findsNothing);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('message_timestamp_msg-bob-recent')),
              )
              .data,
          '2 mins ago',
        );

        // Reply via Bob's chat compose bar -> sends E2EE sketch -> appears in Bob's chat as "Just now".
        await tester.tap(find.byKey(Key('chat_compose_${bob.id}')));
        await tester.pumpAndSettle();
        expect(find.text('To: Bob'), findsOneWidget);

        await tester.drag(
          find.byKey(const Key('sketch_canvas_surface')),
          const Offset(80, 60),
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('send_sketch_button')));
        await tester.pumpAndSettle();

        final sentToBob = session.rawWireMessages.firstWhere(
            (m) => m.senderId == alice.id && m.recipientId == bob.id);

        await tester.tap(find.text('Inbox'));
        await tester.pumpAndSettle();

        // Both Bob's incoming sketch and Alice's outgoing reply are in Bob's chat!
        expect(find.byKey(const Key('message_card_msg-bob-recent')),
            findsOneWidget);
        expect(
          find.byKey(Key('message_card_${sentToBob.id}')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(Key('message_timestamp_${sentToBob.id}')),
              )
              .data,
          'Just now',
        );

        // Navigate back to chat list and open Dana's chat -> shows actual timestamp in isolation.
        await tester.tap(find.byKey(const Key('chat_back_button')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(Key('chat_thread_${dana.id}')));
        await tester.pumpAndSettle();

        expect(
            find.byKey(const Key('message_card_msg-dana-old')), findsOneWidget);
        expect(
            find.byKey(const Key('message_card_msg-bob-recent')), findsNothing);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('message_timestamp_msg-dana-old')),
              )
              .data,
          expectedActualTimestamp,
        );
      },
    );
  });
}
