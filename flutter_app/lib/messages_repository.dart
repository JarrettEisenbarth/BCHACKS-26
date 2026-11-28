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
/// - Local observers only surface messages addressed to, sent by, or unaddressed
///   for the current [LocalUser], and addressed messages can be end-to-end
///   encrypted via [Message.createEncrypted] so relay devices cannot read them.
class MessagesRepository {
  final Ditto _ditto;
  LocalUser _localUser;

  SyncSubscription? _usersSubscription;
  SyncSubscription? _messagesSubscription;
  StoreObserver? _usersObserver;
  StoreObserver? _messagesObserver;

  MessagesRepository(this._ditto, {required LocalUser localUser})
      : _localUser = localUser;

  LocalUser get localUser => _localUser;

  /// Registers mesh-wide sync subscriptions and user-scoped local observers.
  void start() {
    _usersSubscription = _ditto.sync.registerSubscription(
      "SELECT * FROM users",
    );
    _messagesSubscription = _ditto.sync.registerSubscription(
      "SELECT * FROM messages",
    );

    _usersObserver = _ditto.store.registerObserver(
      "SELECT * FROM users WHERE NOT deleted",
    );
    _messagesObserver = _ditto.store.registerObserver(
      "SELECT * FROM messages WHERE NOT deleted "
      "AND (recipientId = :userId OR senderId = :userId OR recipientId IS NULL) "
      "ORDER BY timestamp DESC",
      arguments: {"userId": _localUser.id},
    );
  }

  /// Stream of active users discovered in the mesh.
  Stream<QueryResult>? get userChanges => _usersObserver?.changes;

  /// Stream of messages addressed to, sent by, or broadcast to [localUser].
  Stream<QueryResult>? get messageChanges => _messagesObserver?.changes;

  /// Updates the cached [LocalUser] (for example after changing display name)
  /// and publishes the updated public [User] profile to Ditto.
  Future<void> updateLocalUser(LocalUser updated) async {
    _localUser = updated;
    await upsertUser(updated.user);
  }

  /// Publishes [user]'s public profile (including its public key, never its
  /// private key) to the Ditto mesh.
  Future<void> upsertUser(User user) async {
    await _ditto.store.execute(
      "INSERT INTO users DOCUMENTS (:user) ON ID CONFLICT DO UPDATE",
      arguments: {"user": user.toJson()},
    );
  }

  /// Inserts an unencrypted [Message] (decryptable/readable by all) for basic
  /// testing and nearby mesh unicast delivery.
  Future<Message> sendUnencryptedMessage({
    String? recipientId,
    required Object drawing,
  }) async {
    final message = Message(
      id: generateId(),
      senderId: _localUser.id,
      recipientId: recipientId,
      drawing: drawing,
      encrypted: false,
    );
    await _ditto.store.execute(
      "INSERT INTO messages DOCUMENTS (:message)",
      arguments: {"message": message.toJson()},
    );
    return message;
  }

  /// Encrypts [drawing] for [recipient] and inserts the resulting [Message]
  /// into Ditto for mesh delivery.
  Future<Message> sendEncryptedMessage({
    required User recipient,
    required Object drawing,
  }) async {
    final message = await Message.createEncrypted(
      id: generateId(),
      sender: _localUser,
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
