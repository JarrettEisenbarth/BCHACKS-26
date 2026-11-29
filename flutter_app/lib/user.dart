import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

/// Generates a random RFC 4122 version 4 UUID string suitable for use as a
/// Ditto document `_id` and for `Message.senderId` / `Message.recipientId`.
String generateId([Random? random]) {
  final rng = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));

  // Set version to 4 (0100xxxx) and variant to RFC 4122 (10xxxxxx).
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;

  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-'
      '${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-'
      '${hex.substring(20, 32)}';
}

/// A user synced via Ditto whose [id] matches `Message.senderId` and
/// `Message.recipientId`.
///
/// Only public identity data ([id], [name], [publicKey]) is stored in [User]
/// and synced across the Ditto mesh. Private keys live exclusively on
/// [LocalUser] and are never serialized to Ditto.
class User {
  final String id;
  final String name;

  /// Base64-encoded X25519 public key used by other peers in the mesh to
  /// encrypt messages addressed to this user.
  final String? publicKey;

  final bool deleted;
  final DateTime createdAt;

  User({
    String? id,
    this.name = '',
    this.publicKey,
    this.deleted = false,
    DateTime? createdAt,
  })  : id = id ?? generateId(),
        createdAt = (createdAt ?? DateTime.now()).toUtc();

  factory User.fromJson(Map<String, dynamic> json) => User(
        id: json['_id'] as String,
        name: json['name'] as String? ?? '',
        publicKey: json['publicKey'] as String?,
        deleted: json['deleted'] as bool? ?? false,
        createdAt: json['createdAt'] != null
            ? DateTime.parse(json['createdAt'] as String).toUtc()
            : null,
      );

  Map<String, dynamic> toJson() => {
        '_id': id,
        'name': name,
        if (publicKey != null) 'publicKey': publicKey,
        'deleted': deleted,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  User copyWith({
    String? id,
    String? name,
    String? publicKey,
    bool? deleted,
    DateTime? createdAt,
  }) =>
      User(
        id: id ?? this.id,
        name: name ?? this.name,
        publicKey: publicKey ?? this.publicKey,
        deleted: deleted ?? this.deleted,
        createdAt: createdAt ?? this.createdAt,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is User &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          publicKey == other.publicKey &&
          deleted == other.deleted &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(id, name, publicKey, deleted, createdAt);

  @override
  String toString() =>
      'User(id: $id, name: $name, hasPublicKey: ${publicKey != null}, '
      'deleted: $deleted, createdAt: $createdAt)';
}

/// The local device's user identity together with its private X25519 key pair.
///
/// Sync [user] to Ditto so other devices can discover [User.id] and
/// [User.publicKey]. Keep [keyPair] (or [exportPrivateKey]) strictly in local
/// device storage. Never sync it to Ditto.
class LocalUser {
  static final X25519 _x25519 = X25519();

  final User user;
  final SimpleKeyPair keyPair;

  const LocalUser({
    required this.user,
    required this.keyPair,
  });

  String get id => user.id;

  /// Generates a new [LocalUser] with a fresh UUID v4 [id] (unless provided)
  /// and X25519 key pair.
  static Future<LocalUser> generate({
    String? id,
    String name = '',
  }) async {
    final keyPair = await _x25519.newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    final user = User(
      id: id,
      name: name,
      publicKey: base64Encode(publicKey.bytes),
    );
    return LocalUser(user: user, keyPair: keyPair);
  }

  /// Exports the raw 32-byte X25519 private key as base64 for local-only
  /// persistence (e.g., secure storage on this device).
  Future<String> exportPrivateKey() async {
    final privateBytes = await keyPair.extractPrivateKeyBytes();
    return base64Encode(privateBytes);
  }

  /// Reconstructs a [LocalUser] from a persisted [user] and local base64
  /// private key.
  static Future<LocalUser> fromPrivateKey({
    required User user,
    required String privateKeyBase64,
  }) async {
    final privateBytes = base64Decode(privateKeyBase64);
    final keyPair = await _x25519.newKeyPairFromSeed(privateBytes);
    final derivedPublicKey = base64Encode((await keyPair.extractPublicKey()).bytes);

    if (user.publicKey != null && user.publicKey != derivedPublicKey) {
      throw ArgumentError(
        'Private key does not match user.publicKey for user ${user.id}',
      );
    }

    return LocalUser(
      user: user.publicKey == null
          ? user.copyWith(publicKey: derivedPublicKey)
          : user,
      keyPair: keyPair,
    );
  }
}
