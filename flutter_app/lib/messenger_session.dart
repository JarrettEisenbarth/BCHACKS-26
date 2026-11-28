import 'dart:async';

import 'package:ditto_live/ditto_live.dart';
import 'package:flutter/foundation.dart';

import 'ditto_manager.dart';
import 'drawing_model.dart';
import 'local_user_store.dart';
import 'mesh_config.dart';
import 'mesh_peer_resolver.dart';
import 'message.dart';
import 'messages_repository.dart';
import 'user.dart';

/// Result of attempting to send a sketch to nearby mesh peers.
class SendSketchResult {
  final List<Message> sentMessages;
  int get recipientCount => sentMessages.length;
  bool get deliveredToAny => sentMessages.isNotEmpty;

  const SendSketchResult(this.sentMessages);
}

/// Reactive controller boundary between the Flutter UI and Ditto persistence.
abstract class MessengerSession implements Listenable {
  LocalUser get localUser;
  String get databaseId;
  bool get isSyncActive;
  MeshConfig get meshConfig;
  bool get includeCloudPeersForDev;
  List<DiscoveredMeshPeer> get nearbyPeers;
  List<Message> get messages;
  Map<String, User> get usersById;

  void setSyncActive(bool active);
  void setIncludeCloudPeersForDev(bool enabled);
  Future<void> updateDisplayName(String name);
  Future<SendSketchResult> sendSketch(DrawingPayload payload);
  Future<void> markMessageSeen(String messageId);
  Future<void> deleteMessage(Message message);
  Future<void> disposeSession();
}

/// Production [MessengerSession] backed by [DittoManager], [LocalUserStore],
/// [MeshConfig], and [MessagesRepository].
class DittoMessengerSession extends ChangeNotifier implements MessengerSession {
  final DittoManager _manager;
  final LocalUserStore _localUserStore;
  final MessagesRepository _repository;
  final MeshConfig _meshConfig;

  StreamSubscription<QueryResult>? _messagesSub;
  StreamSubscription<QueryResult>? _usersSub;
  StreamSubscription<PresenceGraph>? _presenceSub;

  LocalUser _localUser;
  PresenceGraph? _latestGraph;
  bool _includeCloudPeersForDev;
  List<DiscoveredMeshPeer> _nearbyPeers = const [];
  List<Message> _messages = const [];
  Map<String, User> _usersById = const {};
  bool _disposed = false;

  DittoMessengerSession._({
    required DittoManager manager,
    required LocalUserStore localUserStore,
    required MessagesRepository repository,
    required LocalUser localUser,
    required MeshConfig meshConfig,
  })  : _manager = manager,
        _localUserStore = localUserStore,
        _repository = repository,
        _localUser = localUser,
        _meshConfig = meshConfig,
        _includeCloudPeersForDev = meshConfig.devAllowCloudPeers,
        _latestGraph = repository.latestPresenceGraph {
    _bindStreams();
    _recomputeNearbyPeers();
  }

  static Future<DittoMessengerSession> open({
    DittoManager? manager,
    LocalUserStore localUserStore = const LocalUserStore(),
    MeshConfig? meshConfig,
  }) async {
    final config = meshConfig ?? MeshConfig.fromDotEnv();
    final dittoManager = manager ?? DittoManager();
    final localUser = await localUserStore.loadOrCreate();
    await dittoManager.open();

    final repository = MessagesRepository(
      dittoManager.ditto,
      localUser: localUser,
    );
    repository.start();
    await repository.upsertUser(localUser.user);

    return DittoMessengerSession._(
      manager: dittoManager,
      localUserStore: localUserStore,
      repository: repository,
      localUser: localUser,
      meshConfig: config,
    );
  }

  void _bindStreams() {
    _messagesSub = _repository.messageChanges?.listen((result) {
      final parsed = <Message>[];
      for (final item in result.items) {
        try {
          parsed.add(Message.fromJson(Map<String, dynamic>.from(item.value)));
        } catch (e) {
          debugPrint('Skipping malformed message document: $e');
        }
      }
      parsed.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      _messages = collapseOutgoingBatches(parsed, localUserId: _localUser.id);
      _safeNotify();
    });

    _usersSub = _repository.userChanges?.listen((result) {
      final map = <String, User>{};
      for (final item in result.items) {
        try {
          final user = User.fromJson(Map<String, dynamic>.from(item.value));
          map[user.id] = user;
        } catch (e) {
          debugPrint('Skipping malformed user document: $e');
        }
      }
      _usersById = Map.unmodifiable(map);
      _recomputeNearbyPeers();
      _safeNotify();
    });

    _presenceSub = _repository.presenceChanges.listen((graph) {
      _latestGraph = graph;
      _recomputeNearbyPeers();
      _safeNotify();
    });
  }

  void _recomputeNearbyPeers() {
    if (!_manager.isSyncActive) {
      _nearbyPeers = const [];
      return;
    }
    final graph = _latestGraph ?? _safeGraphFallback();
    if (graph == null) {
      _nearbyPeers = const [];
      return;
    }
    _nearbyPeers = MeshPeerResolver.resolveReachablePeers(
      graph: graph,
      localUserId: _localUser.id,
      maxHops: _meshConfig.maxHops,
      allowCloudForDev:
          _meshConfig.devAllowCloudPeers && _includeCloudPeersForDev,
      knownUsersById: _usersById,
    );
  }

  PresenceGraph? _safeGraphFallback() {
    try {
      return _manager.ditto.presence.graph;
    } catch (_) {
      return null;
    }
  }

  /// Collapses sibling outgoing unicasts sharing the same `batchId` into a
  /// single representative [Message] so a fan-out to N nearby peers renders as
  /// one Sent card in the sender's Inbox.
  static List<Message> collapseOutgoingBatches(
    List<Message> sortedMessages, {
    required String localUserId,
  }) {
    final seenBatchIds = <String>{};
    final result = <Message>[];
    for (final message in sortedMessages) {
      final batch = message.batchId;
      if (message.senderId == localUserId && batch != null && batch.isNotEmpty) {
        if (!seenBatchIds.add(batch)) continue;
      }
      result.add(message);
    }
    return List.unmodifiable(result);
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  LocalUser get localUser => _localUser;

  @override
  String get databaseId => _manager.databaseId;

  @override
  bool get isSyncActive => _manager.isSyncActive;

  @override
  MeshConfig get meshConfig => _meshConfig;

  @override
  bool get includeCloudPeersForDev =>
      _meshConfig.devAllowCloudPeers && _includeCloudPeersForDev;

  @override
  List<DiscoveredMeshPeer> get nearbyPeers => _nearbyPeers;

  @override
  List<Message> get messages => _messages;

  @override
  Map<String, User> get usersById => _usersById;

  @override
  void setSyncActive(bool active) {
    if (active) {
      _manager.startSync();
    } else {
      _manager.stopSync();
    }
    _recomputeNearbyPeers();
    _safeNotify();
  }

  @override
  void setIncludeCloudPeersForDev(bool enabled) {
    if (!_meshConfig.devAllowCloudPeers) return;
    if (_includeCloudPeersForDev == enabled) return;
    _includeCloudPeersForDev = enabled;
    _recomputeNearbyPeers();
    _safeNotify();
  }

  @override
  Future<void> updateDisplayName(String name) async {
    final trimmed = name.trim();
    final safeName = trimmed.length <= MeshPeerResolver.maxDisplayNameChars
        ? trimmed
        : trimmed.substring(0, MeshPeerResolver.maxDisplayNameChars);
    final updatedUser = _localUser.user.copyWith(name: safeName);
    final updatedLocal = LocalUser(
      user: updatedUser,
      keyPair: _localUser.keyPair,
    );
    await _localUserStore.save(updatedLocal);
    await _repository.updateLocalUser(updatedLocal);
    _localUser = updatedLocal;
    _safeNotify();
  }

  @override
  Future<SendSketchResult> sendSketch(DrawingPayload payload) async {
    _recomputeNearbyPeers();
    if (_nearbyPeers.isEmpty) {
      return const SendSketchResult([]);
    }
    final sent = await _repository.sendNearbyUnicasts(
      peers: _nearbyPeers,
      drawing: payload.toJson(),
    );
    return SendSketchResult(sent);
  }

  @override
  Future<void> markMessageSeen(String messageId) async {
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index != -1 && !_messages[index].seen) {
      final updated = List<Message>.of(_messages);
      updated[index] = updated[index].copyWith(seen: true);
      _messages = List.unmodifiable(updated);
      _safeNotify();
    }
    await _repository.markSeen(messageId);
  }

  @override
  Future<void> deleteMessage(Message message) async {
    final id = message.id;
    if (id == null) return;
    final batch =
        message.senderId == _localUser.id ? message.batchId : null;
    _messages = List.unmodifiable(
      _messages.where((m) {
        if (batch != null && batch.isNotEmpty) {
          return m.batchId != batch;
        }
        return m.id != id;
      }),
    );
    _safeNotify();
    await _repository.deleteMessage(id, batchId: batch);
  }

  @override
  Future<void> disposeSession() async {
    if (_disposed) return;
    _disposed = true;
    await _presenceSub?.cancel();
    await _messagesSub?.cancel();
    await _usersSub?.cancel();
    _repository.dispose();
    await _manager.close();
    super.dispose();
  }
}
