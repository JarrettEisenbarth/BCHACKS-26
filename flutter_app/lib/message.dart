import 'message_crypto.dart';
import 'user.dart';

/// A drawing message synced via Ditto.
///
/// Ditto does not expose a user-queryable document creation timestamp (its
/// internal Hybrid Logical Clock is used only for CRDT conflict resolution),
/// so [timestamp] is stored explicitly as a UTC ISO-8601 string.
///
/// For private messages that mesh through intermediate devices, construct the
/// message with [Message.createEncrypted] so [drawing] holds an end-to-end
/// encrypted envelope that relay peers can sync but cannot read.
class Message {
  final String? id;
  final String senderId;
  final String? recipientId;
  final Object drawing;
  final bool encrypted;
  final bool seen;
  final bool deleted;
  final DateTime timestamp;

  Message({
    this.id,
    required this.senderId,
    this.recipientId,
    required this.drawing,
    this.encrypted = false,
    this.seen = false,
    this.deleted = false,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now().toUtc();

  /// Creates an unencrypted [Message] addressed using [User] instances instead
  /// of raw IDs.
  factory Message.fromUsers({
    String? id,
    required User sender,
    User? recipient,
    required Object drawing,
    bool seen = false,
    bool deleted = false,
    DateTime? timestamp,
  }) =>
      Message(
        id: id,
        senderId: sender.id,
        recipientId: recipient?.id,
        drawing: drawing,
        seen: seen,
        deleted: deleted,
        timestamp: timestamp,
      );

  /// Creates an end-to-end encrypted [Message] addressed from [sender] to
  /// [recipient].
  ///
  /// Intermediate devices in the Ditto mesh can sync and forward the resulting
  /// document, but only [recipient] (and [sender]) can decrypt [drawing].
  static Future<Message> createEncrypted({
    String? id,
    required LocalUser sender,
    required User recipient,
    required Object drawing,
    bool seen = false,
    bool deleted = false,
    DateTime? timestamp,
  }) async {
    final encryptedEnvelope = await MessageCrypto.encryptDrawing(
      drawing: drawing,
      sender: sender,
      recipient: recipient,
    );
    return Message(
      id: id,
      senderId: sender.id,
      recipientId: recipient.id,
      drawing: encryptedEnvelope,
      encrypted: true,
      seen: seen,
      deleted: deleted,
      timestamp: timestamp,
    );
  }

  /// Decrypts [drawing] for [reader], or returns [drawing] directly if this
  /// message is not encrypted.
  ///
  /// Throws [MessageDecryptionException] if [reader] is not addressed by this
  /// message or if the payload cannot be authenticated.
  Future<Object> decryptDrawing(LocalUser reader, {User? peer}) =>
      MessageCrypto.decryptDrawing(
        message: this,
        reader: reader,
        peer: peer,
      );

  /// Returns `true` if this message was sent by [user].
  bool isFrom(User user) => senderId == user.id;

  /// Returns `true` if this message is addressed to [user].
  bool isFor(User user) => recipientId == user.id;

  /// Returns `true` if [user] is allowed to read this message (either it is
  /// unencrypted, or [user] is the sender or addressed recipient).
  bool canBeReadBy(User user) => !encrypted || isFrom(user) || isFor(user);

  factory Message.fromJson(Map<String, dynamic> json) => Message(
        id: json['_id'] as String?,
        senderId: json['senderId'] as String,
        recipientId: json['recipientId'] as String?,
        drawing: json['drawing'] as Object,
        encrypted: json['encrypted'] as bool? ?? false,
        seen: json['seen'] as bool? ?? false,
        deleted: json['deleted'] as bool? ?? false,
        timestamp: DateTime.parse(json['timestamp'] as String),
      );

  Map<String, dynamic> toJson() => {
        if (id != null) '_id': id,
        'senderId': senderId,
        'recipientId': recipientId,
        'drawing': drawing,
        if (encrypted) 'encrypted': true,
        'seen': seen,
        'deleted': deleted,
        'timestamp': timestamp.toUtc().toIso8601String(),
      };

  Message copyWith({
    String? id,
    String? senderId,
    String? recipientId,
    Object? drawing,
    bool? encrypted,
    bool? seen,
    bool? deleted,
    DateTime? timestamp,
  }) =>
      Message(
        id: id ?? this.id,
        senderId: senderId ?? this.senderId,
        recipientId: recipientId ?? this.recipientId,
        drawing: drawing ?? this.drawing,
        encrypted: encrypted ?? this.encrypted,
        seen: seen ?? this.seen,
        deleted: deleted ?? this.deleted,
        timestamp: timestamp ?? this.timestamp,
      );
}
