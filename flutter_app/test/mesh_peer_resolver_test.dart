import 'dart:convert';

import 'package:ditto_live/ditto_live.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_quickstart/mesh_config.dart';
import 'package:flutter_quickstart/mesh_peer_resolver.dart';
import 'package:flutter_quickstart/message.dart';
import 'package:flutter_quickstart/messenger_session.dart';
import 'package:flutter_quickstart/user.dart';

Peer _makePeer({
  required String peerKey,
  String deviceName = 'Phone',
  String? userId,
  String? name,
  String? publicKey,
  bool connectedToServer = false,
  List<Connection> connections = const [],
}) {
  return Peer(
    peerKey: peerKey,
    deviceName: deviceName,
    os: 'iOS',
    isConnectedToDittoServer: connectedToServer,
    isCompatible: true,
    dittoSdkVersion: '5.2.0',
    connections: connections,
    peerMetadata: {
      if (userId != null) 'userId': userId,
      if (name != null) 'name': name,
      if (publicKey != null) 'publicKey': publicKey,
    },
  );
}

Connection _conn(String a, String b, ConnectionType type) => Connection(
      id: '$a<->$b:${type.name}',
      peer1: a,
      peer2: b,
      connectionType: type,
    );

void main() {
  group('MeshConfig', () {
    test('uses safe defaults when env keys are omitted', () {
      final config = MeshConfig.fromEnvMap(const {});
      expect(config.maxHops, 3);
      expect(config.devAllowCloudPeers, isFalse);
    });

    test('parses and clamps hop bounds and dev cloud bool', () {
      expect(
        MeshConfig.fromEnvMap(const {
          'MESH_UNICAST_MAX_HOPS': '2',
          'DEV_ALLOW_CLOUD_PEERS': 'true',
        }).maxHops,
        2,
      );
      expect(
        MeshConfig.fromEnvMap(const {'DEV_ALLOW_CLOUD_PEERS': 'TRUE'})
            .devAllowCloudPeers,
        isTrue,
      );
      expect(
        MeshConfig.fromEnvMap(const {'MESH_UNICAST_MAX_HOPS': '0'}).maxHops,
        1,
      );
      expect(
        MeshConfig.fromEnvMap(const {'MESH_UNICAST_MAX_HOPS': '999'}).maxHops,
        16,
      );
      expect(
        MeshConfig.fromEnvMap(const {'MESH_UNICAST_MAX_HOPS': 'abc'}).maxHops,
        3,
      );
    });
  });

  group('MeshPeerResolver metadata safety', () {
    test('truncates long names, stays well below 4KB, and never leaks secrets',
        () async {
      final longName = 'A' * 500;
      final local = await LocalUser.generate(name: longName);
      final privateKey = await local.exportPrivateKey();

      final meta = MeshPeerResolver.buildLocalPeerMetadata(local.user);
      final encoded = jsonEncode(meta);

      expect(meta['userId'], local.id);
      expect((meta['name'] as String).length, 64);
      expect(meta['publicKey'], local.user.publicKey);
      expect(utf8.encode(encoded).length, lessThan(512));
      expect(encoded, isNot(contains(privateKey)));
    });
  });

  group('MeshPeerResolver multi-hop BFS', () {
    test('resolves 1..N P2P hops, enforces maxHops cutoff, and handles cycles',
        () {
      // Topology:
      // local (key-0) --BLE--> bob (key-1, hop 1)
      // bob (key-1) --p2pWifi--> charlie (key-2, hop 2)
      // local (key-0) --accessPoint--> dana (key-3, hop 1) --BLE--> charlie (cycle, still hop 2)
      // charlie (key-2) --BLE--> eve (key-4, hop 3)
      // eve (key-4) --BLE--> frank (key-5, hop 4 - beyond maxHops=2 & maxHops=3)
      final c01 = _conn('key-0', 'key-1', ConnectionType.bluetooth);
      final c03 = _conn('key-0', 'key-3', ConnectionType.accessPoint);
      final c12 = _conn('key-1', 'key-2', ConnectionType.p2pWifi);
      final c32 = _conn('key-3', 'key-2', ConnectionType.bluetooth);
      final c24 = _conn('key-2', 'key-4', ConnectionType.bluetooth);
      final c45 = _conn('key-4', 'key-5', ConnectionType.bluetooth);

      final graph = PresenceGraph(
        localPeer: _makePeer(
          peerKey: 'key-0',
          userId: 'user-local',
          connections: [c01, c03],
        ),
        remotePeers: {
          _makePeer(
            peerKey: 'key-1',
            userId: 'user-bob',
            name: 'Bob',
            connections: [c01, c12],
          ),
          _makePeer(
            peerKey: 'key-2',
            userId: 'user-charlie',
            name: 'Charlie',
            connections: [c12, c32, c24],
          ),
          _makePeer(
            peerKey: 'key-3',
            userId: 'user-dana',
            name: 'Dana',
            connections: [c03, c32],
          ),
          _makePeer(
            peerKey: 'key-4',
            userId: 'user-eve',
            name: 'Eve',
            connections: [c24, c45],
          ),
          _makePeer(
            peerKey: 'key-5',
            userId: 'user-frank',
            name: 'Frank',
            connections: [c45],
          ),
        },
      );

      final within2 = MeshPeerResolver.resolveReachablePeers(
        graph: graph,
        localUserId: 'user-local',
        maxHops: 2,
      );
      expect(
        within2.map((p) => '${p.userId}:${p.hopCount}').toList(),
        ['user-bob:1', 'user-dana:1', 'user-charlie:2'],
      );

      final charlie = within2.firstWhere((p) => p.userId == 'user-charlie');
      expect(
        charlie.connectionTypes,
        containsAll([ConnectionType.p2pWifi, ConnectionType.bluetooth]),
      );

      final within3 = MeshPeerResolver.resolveReachablePeers(
        graph: graph,
        localUserId: 'user-local',
        maxHops: 3,
      );
      expect(within3.map((p) => p.userId), contains('user-eve'));
      expect(within3.map((p) => p.userId), isNot(contains('user-frank')));
      expect(within3.map((p) => p.userId), isNot(contains('user-local')));
    });

    test('excludes cloud/WebSocket peers unless allowCloudForDev is enabled',
        () {
      final wsConn = _conn('key-0', 'key-ws', ConnectionType.webSocket);
      final graph = PresenceGraph(
        localPeer: _makePeer(
          peerKey: 'key-0',
          userId: 'user-local',
          connectedToServer: true,
          connections: [wsConn],
        ),
        remotePeers: {
          _makePeer(
            peerKey: 'key-ws',
            userId: 'user-ws',
            name: 'WS Peer',
            connections: [wsConn],
          ),
          _makePeer(
            peerKey: 'key-cloud-only',
            userId: 'user-cloud',
            name: 'Cloud Peer',
            connectedToServer: true,
          ),
        },
      );

      final syncedUsers = {
        'user-emulator': User(
          id: 'user-emulator',
          name: 'Emulator Peer',
          publicKey: 'pubkey-emu',
        ),
      };

      // Strictly P2P (default): zero peers reachable.
      final p2pOnly = MeshPeerResolver.resolveReachablePeers(
        graph: graph,
        localUserId: 'user-local',
        maxHops: 3,
        allowCloudForDev: false,
        knownUsersById: syncedUsers,
      );
      expect(p2pOnly, isEmpty);

      // Dev cloud enabled: WebSocket + Ditto Server peers become reachable.
      final withDevCloud = MeshPeerResolver.resolveReachablePeers(
        graph: graph,
        localUserId: 'user-local',
        maxHops: 3,
        allowCloudForDev: true,
        knownUsersById: syncedUsers,
      );
      expect(
        withDevCloud.map((p) => p.userId).toSet(),
        {'user-ws', 'user-cloud', 'user-emulator'},
      );
      final emu =
          withDevCloud.firstWhere((p) => p.userId == 'user-emulator');
      expect(emu.isCloudFallback, isTrue);
      expect(emu.hopBadgeLabel, 'Cloud (dev)');
    });
  });

  group('Outgoing nearby-unicast batch collapsing', () {
    test('collapses outgoing messages sharing a batchId into one Sent entry',
        () {
      final t = DateTime.utc(2026, 11, 28, 22);
      final messages = [
        Message(
          id: 'm1',
          senderId: 'alice',
          recipientId: 'bob',
          drawing: const {'strokes': []},
          batchId: 'batch-1',
          timestamp: t,
        ),
        Message(
          id: 'm2',
          senderId: 'alice',
          recipientId: 'charlie',
          drawing: const {'strokes': []},
          batchId: 'batch-1',
          timestamp: t,
        ),
        Message(
          id: 'm3',
          senderId: 'bob',
          recipientId: 'alice',
          drawing: const {'strokes': []},
          batchId: 'batch-other',
          timestamp: t,
        ),
      ];

      final collapsed = DittoMessengerSession.collapseOutgoingBatches(
        messages,
        localUserId: 'alice',
      );
      expect(collapsed.length, 2);
      expect(collapsed.map((m) => m.id).toList(), ['m1', 'm3']);
    });
  });
}
