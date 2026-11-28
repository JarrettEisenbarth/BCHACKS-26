import 'dart:async';

import 'package:ditto_live/ditto_live.dart';
import 'package:flutter/foundation.dart';

import 'ditto_manager.dart';
import 'drawing_model.dart';
import 'local_user_store.dart';
import 'message.dart';
import 'messages_repository.dart';
import 'user.dart';

/// Reactive controller boundary between the Flutter UI and Ditto persistence.
///
/// Keeping this interface clean lets widget tests exercise the full multi-tab
/// drawing/inbox/mesh experience deterministically without native FFI setup.
abstract class MessengerSession implements Listenable {
  LocalUser get localUser;
  String get databaseId;
  bool get isSyncActive;
  List<Message> get messages;
  Map<String, User> get usersById;

  void setSyncActive(bool active);
  Future<void> updateDisplayName(String name);
  Future<Message> sendSketch(DrawingPayload payload);
  Future<void> markMessageSeen(String messageId);
  Future<void> deleteMessage(String messageId);
  Future<void> disposeSession();
}

/// Production [MessengerSession] backed by [DittoManager], [LocalUserStore],
/// and [MessagesRepository].
class DittoMessengerSession extends ChangeNotifier implements MessengerSession {
  final DittoManager _manager;
  final LocalUserStore _localUserStore;
  final MessagesRepository _repository;

  StreamSubscription<QueryResult>? _messagesSub;
  StreamSubscription<QueryResult>? _usersSub;

  LocalUser _localUser;
  List<Message> _messages = const [];
  Map<String, User> _usersById = const {};
  bool _disposed = false;

  DittoMessengerSession._({
    required DittoManager manager,
    required LocalUserStore localUserStore,
    required MessagesRepository repository,
    required LocalUser localUser,
  })  : _manager = manager,
        _localUserStore = localUserStore,
        _repository = repository,
        _localUser = localUser {
    _bindStreams();
  }

  static Future<DittoMessengerSession> open({
    DittoManager? manager,
    LocalUserStore localUserStore = const LocalUserStore(),
  }) async {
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
      _messages = List.unmodifiable(parsed);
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
      _safeNotify();
    });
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
    _safeNotify();
  }

  @override
  Future<void> updateDisplayName(String name) async {
    final trimmed = name.trim();
    final updatedUser = _localUser.user.copyWith(name: trimmed);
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
  Future<Message> sendSketch(DrawingPayload payload) {
    return _repository.sendUnencryptedMessage(
      drawing: payload.toJson(),
    );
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
  Future<void> deleteMessage(String messageId) async {
    _messages = List.unmodifiable(
      _messages.where((m) => m.id != messageId),
    );
    _safeNotify();
    await _repository.deleteMessage(messageId);
  }

  @override
  Future<void> disposeSession() async {
    if (_disposed) return;
    _disposed = true;
    await _messagesSub?.cancel();
    await _usersSub?.cancel();
    _repository.dispose();
    await _manager.close();
    super.dispose();
  }
}
