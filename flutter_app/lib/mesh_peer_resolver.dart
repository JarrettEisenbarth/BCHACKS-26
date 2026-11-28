import 'dart:collection';
import 'dart:convert';

import 'package:ditto_live/ditto_live.dart';

import 'user.dart';

/// A nearby mesh peer resolved from Ditto's [PresenceGraph] (or dev cloud
/// fallback when explicitly enabled).
class DiscoveredMeshPeer {
  final String userId;
  final String name;
  final String? publicKey;
  final String deviceName;

  /// Shortest P2P hop distance from the local device (`1..maxHops`), or `null`
  /// when discovered solely via the dev-only cloud fallback.
  final int? hopCount;
  final Set<ConnectionType> connectionTypes;
  final bool isCloudFallback;

  const DiscoveredMeshPeer({
    required this.userId,
    this.name = '',
    this.publicKey,
    this.deviceName = '',
    required this.hopCount,
    this.connectionTypes = const {},
    this.isCloudFallback = false,
  });

  String get displayLabel {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) return trimmed;
    final dev = deviceName.trim();
    final shortId = userId.length <= 8 ? userId : userId.substring(0, 8);
    return dev.isNotEmpty ? '$dev ($shortId)' : 'Peer $shortId';
  }

  String get hopBadgeLabel {
    if (isCloudFallback || hopCount == null) return 'Cloud (dev)';
    return hopCount == 1 ? '1 hop' : '$hopCount hops';
  }
}

/// Pure presence-metadata & multi-hop BFS graph resolver.
class MeshPeerResolver {
  /// Ditto enforces a 4 KB JSON limit on `presence.peerMetadata`. Keep our
  /// payload well below that ceiling (~180 bytes typical).
  static const int maxDisplayNameChars = 64;
  static const int maxMetadataBytes = 3500;

  /// Builds a safe, size-bounded metadata dictionary for
  /// `ditto.presence.peerMetadata`. Never includes private key material.
  static Map<String, dynamic> buildLocalPeerMetadata(User user) {
    final trimmedName = user.name.trim();
    final safeName = trimmedName.length <= maxDisplayNameChars
        ? trimmedName
        : trimmedName.substring(0, maxDisplayNameChars);

    final metadata = <String, dynamic>{
      'userId': user.id,
      if (safeName.isNotEmpty) 'name': safeName,
      if (user.publicKey != null && user.publicKey!.isNotEmpty)
        'publicKey': user.publicKey,
    };

    final encodedLength = utf8.encode(jsonEncode(metadata)).length;
    if (encodedLength > maxMetadataBytes) {
      return <String, dynamic>{
        'userId': user.id,
        if (user.publicKey != null && user.publicKey!.isNotEmpty)
          'publicKey': user.publicKey,
      };
    }
    return metadata;
  }

  /// Returns `true` if [type] is a local P2P radio/LAN link (or WebSocket when
  /// [allowCloudForDev] is enabled).
  static bool isAllowedTransport(
    ConnectionType type, {
    required bool allowCloudForDev,
  }) {
    return switch (type) {
      ConnectionType.bluetooth ||
      ConnectionType.p2pWifi ||
      ConnectionType.accessPoint ||
      ConnectionType.multicast =>
        true,
      ConnectionType.webSocket => allowCloudForDev,
    };
  }

  /// Finds all unique mesh peers reachable within `1..maxHops` in [graph],
  /// excluding [localUserId].
  ///
  /// When [allowCloudForDev] is `true`, peers connected to Ditto Cloud (either
  /// flagged in [graph] or synced into [knownUsersById] via Ditto Server) are
  /// appended with `isCloudFallback: true` so emulator testing works without
  /// physical BLE/Wi-Fi P2P links.
  static List<DiscoveredMeshPeer> resolveReachablePeers({
    required PresenceGraph graph,
    required String localUserId,
    required int maxHops,
    bool allowCloudForDev = false,
    Map<String, User> knownUsersById = const {},
  }) {
    if (maxHops < 1) return const [];

    final localKey = graph.localPeer.peerKey;
    final peersByKey = <String, Peer>{
      if (localKey.isNotEmpty) localKey: graph.localPeer,
    };
    for (final remote in graph.remotePeers) {
      if (remote.peerKey.isNotEmpty) {
        peersByKey[remote.peerKey] = remote;
      }
    }

    // Build undirected adjacency map: peerKey -> neighborPeerKey -> transports.
    final adjacency = <String, Map<String, Set<ConnectionType>>>{};
    void addEdge(String a, String b, ConnectionType type) {
      if (a.isEmpty || b.isEmpty || a == b) return;
      (adjacency[a] ??= <String, Set<ConnectionType>>{})
          .putIfAbsent(b, () => <ConnectionType>{})
          .add(type);
      (adjacency[b] ??= <String, Set<ConnectionType>>{})
          .putIfAbsent(a, () => <ConnectionType>{})
          .add(type);
    }

    for (final peer in [graph.localPeer, ...graph.remotePeers]) {
      for (final conn in peer.connections) {
        if (isAllowedTransport(
          conn.connectionType,
          allowCloudForDev: allowCloudForDev,
        )) {
          addEdge(conn.peer1, conn.peer2, conn.connectionType);
        }
      }
    }

    // Breadth-first search from localPeer up to maxHops.
    final hopByPeerKey = <String, int>{};
    final linkTypesByPeerKey = <String, Set<ConnectionType>>{};

    if (localKey.isNotEmpty) {
      hopByPeerKey[localKey] = 0;
      final queue = Queue<String>()..add(localKey);

      while (queue.isNotEmpty) {
        final current = queue.removeFirst();
        final currentHop = hopByPeerKey[current]!;
        if (currentHop >= maxHops) continue;

        final neighbors = adjacency[current];
        if (neighbors == null) continue;

        for (final entry in neighbors.entries) {
          final nextKey = entry.key;
          final nextHop = currentHop + 1;
          final previousHop = hopByPeerKey[nextKey];
          if (previousHop == null) {
            hopByPeerKey[nextKey] = nextHop;
            linkTypesByPeerKey[nextKey] = Set<ConnectionType>.of(entry.value);
            queue.add(nextKey);
          } else if (previousHop == nextHop) {
            // Record parallel transports at the same shortest hop distance.
            linkTypesByPeerKey[nextKey]?.addAll(entry.value);
          }
        }
      }
    }

    final resolvedByUserId = <String, DiscoveredMeshPeer>{};

    for (final entry in hopByPeerKey.entries) {
      final peerKey = entry.key;
      final hop = entry.value;
      if (hop < 1 || hop > maxHops) continue;

      final peer = peersByKey[peerKey];
      if (peer == null) continue;

      final candidate = _peerToDiscovered(
        peer: peer,
        localUserId: localUserId,
        hopCount: hop,
        connectionTypes: linkTypesByPeerKey[peerKey] ?? const {},
        isCloudFallback: false,
        knownUsersById: knownUsersById,
      );
      if (candidate == null) continue;

      final existing = resolvedByUserId[candidate.userId];
      if (existing == null ||
          (existing.hopCount != null && hop < existing.hopCount!)) {
        resolvedByUserId[candidate.userId] = candidate;
      }
    }

    if (allowCloudForDev) {
      // 1. Remote peers present in graph connected to Ditto Server.
      for (final remote in graph.remotePeers) {
        if (!remote.isConnectedToDittoServer &&
            !graph.localPeer.isConnectedToDittoServer) {
          continue;
        }
        final candidate = _peerToDiscovered(
          peer: remote,
          localUserId: localUserId,
          hopCount: null,
          connectionTypes: const {},
          isCloudFallback: true,
          knownUsersById: knownUsersById,
        );
        if (candidate != null) {
          resolvedByUserId.putIfAbsent(candidate.userId, () => candidate);
        }
      }

      // 2. Synced User records delivered via Ditto Cloud Server (Big Peer nodes
      //    are not added as intermediate graph edges in PresenceGraph).
      for (final user in knownUsersById.values) {
        if (user.deleted || user.id == localUserId) continue;
        resolvedByUserId.putIfAbsent(
          user.id,
          () => DiscoveredMeshPeer(
            userId: user.id,
            name: user.name,
            publicKey: user.publicKey,
            deviceName: 'Cloud peer',
            hopCount: null,
            isCloudFallback: true,
          ),
        );
      }
    }

    final list = resolvedByUserId.values.toList()
      ..sort((a, b) {
        if (a.isCloudFallback != b.isCloudFallback) {
          return a.isCloudFallback ? 1 : -1;
        }
        final hopCompare = (a.hopCount ?? 999).compareTo(b.hopCount ?? 999);
        if (hopCompare != 0) return hopCompare;
        return a.displayLabel.toLowerCase().compareTo(
              b.displayLabel.toLowerCase(),
            );
      });

    return List.unmodifiable(list);
  }

  static DiscoveredMeshPeer? _peerToDiscovered({
    required Peer peer,
    required String localUserId,
    required int? hopCount,
    required Set<ConnectionType> connectionTypes,
    required bool isCloudFallback,
    required Map<String, User> knownUsersById,
  }) {
    final rawUserId = peer.peerMetadata['userId'];
    if (rawUserId is! String) return null;
    final userId = rawUserId.trim();
    if (userId.isEmpty || userId == localUserId) return null;

    final knownUser = knownUsersById[userId];
    final metaName = peer.peerMetadata['name'];
    final metaPubKey = peer.peerMetadata['publicKey'];

    final resolvedName = (metaName is String && metaName.trim().isNotEmpty)
        ? metaName.trim()
        : (knownUser?.name ?? '');
    final resolvedPubKey =
        (metaPubKey is String && metaPubKey.trim().isNotEmpty)
            ? metaPubKey.trim()
            : knownUser?.publicKey;

    return DiscoveredMeshPeer(
      userId: userId,
      name: resolvedName,
      publicKey: resolvedPubKey,
      deviceName: peer.deviceName,
      hopCount: hopCount,
      connectionTypes: Set.unmodifiable(connectionTypes),
      isCloudFallback: isCloudFallback,
    );
  }
}
