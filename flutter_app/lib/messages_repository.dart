import 'package:ditto_live/ditto_live.dart';

import 'message.dart';
import 'user.dart';

/// Owns the `users` and `messages` collections against a ready [Ditto]
/// instance.
///
/// Mesh relay design:
/// - Subscriptions sync **all** `users` and `messages` documents across peers
///   so intermediate devices automatically store-and-forward messages across the
///   Ditto mesh to reach the intended recipient.
/// - Local observers only surface messages addressed to (or sent by) the
///   current [LocalUser], and addressed messages are end-to-end encrypted via
///   [Message.createEncrypted] so relay devices cannot read their contents.
class MessagesRepository {
  final Ditto _ditto;
  final LocalUser localUser;

  SyncSubscription? _usersSubscription;
  SyncSubscription? _messagesSubscription;
  StoreObserver? _usersObserver;
  StoreObserver? _messagesObserver;

  MessagesRepository(this._ditto, {required this.localUser});

  /// Registers mesh-wide sync subscriptions and user-scoped local observers.
  void start() {
    // Subscribe to all users and messages so this device participates in
    // multi-hop mesh relaying for other peers.
    _usersSubscription = _ditto.sync.registerSubscription(
      "SELECT * FROM users",
    );
    _messagesSubscription = _ditto.sync.registerSubscription(
      "SELECT * FROM messages",
    );

    // Local observers filter to active users and messages relevant to this user.
    _usersObserver = _ditto.store.registerObserver(
      "SELECT * FROM users WHERE NOT deleted",
    );
    _messagesObserver = _ditto.store.registerObserver(
      "SELECT * FROM messages WHERE NOT deleted "
      "AND (recipientId = :userId OR senderId = :userId OR recipientId IS NULL)",
      arguments: {"userId": localUser.id},
    );
  }

  /// Stream of active users discovered in the mesh.
  Stream<QueryResult>? get userChanges => _usersObserver?.changes;

  /// Stream of messages addressed to, sent by, or broadcast to [localUser].
  Stream<QueryResult>? get messageChanges => _messagesObserver?.changes;

  /// Publishes [user]'s public profile (including its public key, never its
  /// private key) to the Ditto mesh.
  Future<void> upsertUser(User user) async {
    await _ditto.store.execute(
      "INSERT INTO users DOCUMENTS (:user) ON ID CONFLICT DO UPDATE",
      arguments: {"user": user.toJson()},
    );
  }

  /// Encrypts [drawing] for [recipient] and inserts the resulting [Message]
  /// into Ditto for mesh delivery.
  Future<Message> sendEncryptedMessage({
    required User recipient,
    required Object drawing,
  }) async {
    final message = await Message.createEncrypted(
      sender: localUser,
      recipient: recipient,
      drawing: drawing,
    );
    await _ditto.store.execute(
      "INSERT INTO messages DOCUMENTS (:message)",
      arguments: {"message": message.toJson()},
    );
    return message;
  }

  /// Marks a message as seen.
  Future<void> markSeen(String id) async {
    await _ditto.store.execute(
      "UPDATE messages SET seen = true WHERE _id = :id",
      arguments: {"id": id},
    );
  }

  /// Soft-deletes a message.
  Future<void> deleteMessage(String id) async {
    await _ditto.store.execute(
      "UPDATE messages SET deleted = true WHERE _id = :id",
      arguments: {"id": id},
    );
  }

  /// Cancels all subscriptions and observers on teardown.
  void dispose() {
    _usersObserver?.cancel();
    _messagesObserver?.cancel();
    _usersSubscription?.cancel();
    _messagesSubscription?.cancel();
    _usersObserver = null;
    _messagesObserver = null;
    _usersSubscription = null;
    _messagesSubscription = null;
  }
}
