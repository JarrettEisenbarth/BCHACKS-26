/// A drawing message synced via Ditto.
///
/// Ditto does not expose a user-queryable document creation timestamp (its
/// internal Hybrid Logical Clock is used only for CRDT conflict resolution),
/// so [timestamp] is stored explicitly as a UTC ISO-8601 string.
class Message {
  final String? id;
  final String senderId;
  final String? recipientId;
  final Object drawing;
  final bool seen;
  final bool deleted;
  final DateTime timestamp;

  Message({
    this.id,
    required this.senderId,
    this.recipientId,
    required this.drawing,
    this.seen = false,
    this.deleted = false,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now().toUtc();

  factory Message.fromJson(Map<String, dynamic> json) => Message(
        id: json['_id'] as String?,
        senderId: json['senderId'] as String,
        recipientId: json['recipientId'] as String?,
        drawing: json['drawing'] as Object,
        seen: json['seen'] as bool? ?? false,
        deleted: json['deleted'] as bool? ?? false,
        timestamp: DateTime.parse(json['timestamp'] as String),
      );

  Map<String, dynamic> toJson() => {
        if (id != null) '_id': id,
        'senderId': senderId,
        'recipientId': recipientId,
        'drawing': drawing,
        'seen': seen,
        'deleted': deleted,
        'timestamp': timestamp.toUtc().toIso8601String(),
      };

  Message copyWith({
    String? id,
    String? senderId,
    String? recipientId,
    Object? drawing,
    bool? seen,
    bool? deleted,
    DateTime? timestamp,
  }) =>
      Message(
        id: id ?? this.id,
        senderId: senderId ?? this.senderId,
        recipientId: recipientId ?? this.recipientId,
        drawing: drawing ?? this.drawing,
        seen: seen ?? this.seen,
        deleted: deleted ?? this.deleted,
        timestamp: timestamp ?? this.timestamp,
      );
}
