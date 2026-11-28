import 'package:ditto_live/ditto_live.dart' show ConnectionType;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
  bool _includeCloudPeersForDev;
  List<DiscoveredMeshPeer> _p2pPeers;
  final List<DiscoveredMeshPeer> _cloudPeers;
  final List<Message> _rawMessages = [];
  final Map<String, User> _usersById = {};

  FakeMessengerSession(
    this._localUser, {
    MeshConfig meshConfig = const MeshConfig(maxHops: 3),
    List<DiscoveredMeshPeer> p2pPeers = const [],
    List<DiscoveredMeshPeer> cloudPeers = const [],
  })  : _meshConfig = meshConfig,
        _includeCloudPeersForDev = meshConfig.devAllowCloudPeers,
        _p2pPeers = p2pPeers,
        _cloudPeers = cloudPeers;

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

  List<Message> get rawWireMessages => List.unmodifiable(_rawMessages);

  @override
  List<Message> get messages => DittoMessengerSession.collapseOutgoingBatches(
        _rawMessages,
        localUserId: _localUser.id,
      );

  @override
  Map<String, User> get usersById => Map.unmodifiable(_usersById);

  void setNearbyP2pPeers(List<DiscoveredMeshPeer> peers) {
    _p2pPeers = peers;
    notifyListeners();
  }

  void simulateIncomingMessage(Message message, {User? senderProfile}) {
    if (senderProfile != null) {
      _usersById[senderProfile.id] = senderProfile;
    }
    _rawMessages.insert(0, message);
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
  Future<SendSketchResult> sendSketch(DrawingPayload payload) async {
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

  group('MeshMessengerShell nearby unicast & UI flow', () {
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

        await tester.pumpWidget(MeshSketchApp(injectedSession: session));
        await tester.pumpAndSettle();

        expect(
          find.text('To: Nearby mesh (0 peers ≤ 3 hops)'),
          findsOneWidget,
        );

        // Draw a stroke and try sending with 0 peers nearby -> keeps drawing!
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
        // Canvas still has stroke so Send remains enabled!
        expect(tester.widget<FilledButton>(sendBtnFinder).onPressed, isNotNull);

        // Now Bob (1 hop BLE) and Charlie (2 hops P2P Wi-Fi) come in range!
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

        expect(
          find.text('To: Nearby mesh (2 peers ≤ 3 hops)'),
          findsOneWidget,
        );

        // Dismiss earlier snackbar instantly and send!
        ScaffoldMessenger.of(
          tester.element(sendBtnFinder),
        ).removeCurrentSnackBar();
        await tester.pumpAndSettle();

        await tester.tap(sendBtnFinder);
        await tester.pumpAndSettle();

        // Verify 2 individual unencrypted unicasts were created on the wire!
        expect(session.rawWireMessages.length, 2);
        expect(
          session.rawWireMessages.map((m) => m.recipientId).toSet(),
          {bob.id, charlie.id},
        );
        for (final wireMsg in session.rawWireMessages) {
          expect(wireMsg.encrypted, isFalse);
          expect(wireMsg.senderPublicKey, alice.user.publicKey);
        }
        // Collapsed into 1 Sent entry for Alice's Inbox.
        expect(session.messages.length, 1);
        expect(
          find.text('Unicast sketch sent to 2 nearby peers'),
          findsOneWidget,
        );

        // Simulate incoming unicast from Bob.
        final incoming = Message(
          id: 'msg-from-bob-1',
          senderId: bob.id,
          recipientId: alice.id,
          senderName: 'Bob',
          senderPublicKey: bob.user.publicKey,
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

        // Navigate to Inbox tab -> verify seen & delete.
        await tester.tap(find.text('Inbox'));
        await tester.pumpAndSettle();

        expect(find.text('From Bob'), findsOneWidget);
        expect(find.text('Sent to nearby mesh'), findsOneWidget);

        await tester.tap(find.byKey(const Key('message_card_msg-from-bob-1')));
        await tester.pumpAndSettle();
        expect(
          session.rawWireMessages
              .firstWhere((m) => m.id == 'msg-from-bob-1')
              .seen,
          isTrue,
        );

        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();

        await tester.drag(
          find.byKey(const Key('dismiss_message_msg-from-bob-1')),
          const Offset(-500, 0),
        );
        await tester.pumpAndSettle();
        expect(find.text('From Bob'), findsNothing);

        // Navigate to Mesh tab -> verify nearby hop rows and hidden dev switch.
        await tester.tap(find.text('Mesh'));
        await tester.pumpAndSettle();

        expect(find.text('1 hop'), findsOneWidget);
        expect(find.text('2 hops'), findsOneWidget);
        expect(find.byKey(const Key('dev_cloud_peers_switch')), findsNothing);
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

      await tester.pumpWidget(MeshSketchApp(injectedSession: session));
      await tester.pumpAndSettle();

      expect(find.text('Dev cloud'), findsOneWidget);
      expect(find.text('To: Nearby mesh (1 peer ≤ 2 hops)'), findsOneWidget);

      await tester.tap(find.text('Mesh'));
      await tester.pumpAndSettle();

      final devSwitch = find.byKey(const Key('dev_cloud_peers_switch'));
      await tester.ensureVisible(devSwitch);
      await tester.pumpAndSettle();
      expect(devSwitch, findsOneWidget);
      await tester.tap(devSwitch);
      await tester.pumpAndSettle();

      expect(session.includeCloudPeersForDev, isFalse);
      expect(session.nearbyPeers, isEmpty);
    });
  });
}
