import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'drawing_model.dart';
import 'mesh_peer_resolver.dart';
import 'message.dart';
import 'user.dart';

/// Represents the local user's single active main unicast ("introduction").
///
/// While active, this drawing is automatically sent as an unencrypted unicast
/// [Message] (`recipientId = peer.userId`, `batchId = batchId`) to every newly
/// discovered mesh peer within `maxHops` until the user replaces or clears it.
@immutable
class ActiveUnicast {
  final String batchId;
  final Map<String, dynamic> drawing;
  final DateTime updatedAt;
  final Set<String> deliveredPeerIds;

  ActiveUnicast({
    required this.batchId,
    required Map<String, dynamic> drawing,
    DateTime? updatedAt,
    Iterable<String> deliveredPeerIds = const [],
  })  : drawing = Map<String, dynamic>.unmodifiable(
          Map<String, dynamic>.from(drawing),
        ),
        updatedAt = (updatedAt ?? DateTime.now()).toUtc(),
        deliveredPeerIds = Set<String>.unmodifiable(
          deliveredPeerIds
              .map((id) => id.trim())
              .where((id) => id.isNotEmpty),
        );

  int get deliveredCount => deliveredPeerIds.length;

  bool hasDeliveredTo(String userId) => deliveredPeerIds.contains(userId);

  DrawingPayload? get drawingPayload => DrawingPayload.tryParse(drawing);

  /// Returns deduplicated reachable peers that have not yet been sent this
  /// active unicast (excluding [localUserId] and any [inFlightPeerIds]).
  List<DiscoveredMeshPeer> selectUndeliveredPeers(
    Iterable<DiscoveredMeshPeer> nearbyPeers, {
    required String localUserId,
    Set<String> inFlightPeerIds = const {},
  }) {
    final seenTargets = <String>{};
    final result = <DiscoveredMeshPeer>[];
    for (final peer in nearbyPeers) {
      final targetId = peer.userId.trim();
      if (targetId.isEmpty || targetId == localUserId) continue;
      if (deliveredPeerIds.contains(targetId)) continue;
      if (inFlightPeerIds.contains(targetId)) continue;
      if (seenTargets.add(targetId)) {
        result.add(peer);
      }
    }
    return List.unmodifiable(result);
  }

  /// Builds the single representative Sent [Message] shown in the local user's
  /// Inbox for this active main unicast, even before any peer has come in range.
  Message toRepresentativeMessage({required User sender}) {
    final trimmedName = sender.name.trim();
    return Message(
      id: batchId,
      senderId: sender.id,
      recipientId: null,
      drawing: drawing,
      encrypted: false,
      seen: true,
      timestamp: updatedAt,
      senderName: trimmedName.isEmpty ? null : trimmedName,
      senderPublicKey: sender.publicKey,
      batchId: batchId,
    );
  }

  ActiveUnicast copyWith({
    String? batchId,
    Map<String, dynamic>? drawing,
    DateTime? updatedAt,
    Iterable<String>? deliveredPeerIds,
  }) =>
      ActiveUnicast(
        batchId: batchId ?? this.batchId,
        drawing: drawing ?? this.drawing,
        updatedAt: updatedAt ?? this.updatedAt,
        deliveredPeerIds: deliveredPeerIds ?? this.deliveredPeerIds,
      );

  Map<String, dynamic> toJson() => {
        'batchId': batchId,
        'drawing': drawing,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'deliveredPeerIds': deliveredPeerIds.toList()..sort(),
      };

  factory ActiveUnicast.fromJson(Map<String, dynamic> json) {
    final rawBatchId = json['batchId'];
    final rawDrawing = json['drawing'];
    if (rawBatchId is! String ||
        rawBatchId.trim().isEmpty ||
        rawDrawing is! Map) {
      throw const FormatException('Invalid ActiveUnicast JSON');
    }
    final rawDelivered = json['deliveredPeerIds'];
    final delivered = <String>[];
    if (rawDelivered is List) {
      for (final item in rawDelivered) {
        if (item is String && item.trim().isNotEmpty) {
          delivered.add(item.trim());
        }
      }
    }
    final rawUpdatedAt = json['updatedAt'];
    final parsedTime = rawUpdatedAt is String
        ? DateTime.tryParse(rawUpdatedAt)?.toUtc()
        : null;

    return ActiveUnicast(
      batchId: rawBatchId.trim(),
      drawing: Map<String, dynamic>.from(rawDrawing),
      updatedAt: parsedTime,
      deliveredPeerIds: delivered,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ActiveUnicast &&
          batchId == other.batchId &&
          updatedAt == other.updatedAt &&
          setEquals(deliveredPeerIds, other.deliveredPeerIds) &&
          jsonEncode(drawing) == jsonEncode(other.drawing);

  @override
  int get hashCode => Object.hash(
        batchId,
        updatedAt,
        Object.hashAllUnordered(deliveredPeerIds),
        jsonEncode(drawing),
      );
}

/// Persists the local device's single [ActiveUnicast] and its delivered peer
/// set in `SharedPreferences` so automatic broadcast to newly encountered peers
/// continues across app restarts without re-sending duplicates to old peers.
class ActiveUnicastStore extends ChangeNotifier {
  static const String _storageKey = 'active_main_unicast_v1';

  final SharedPreferences? _injectedPrefs;
  ActiveUnicast? _active;

  ActiveUnicastStore([this._injectedPrefs]);

  Future<SharedPreferences> _getPrefs() async =>
      _injectedPrefs ?? await SharedPreferences.getInstance();

  ActiveUnicast? get activeUnicast => _active;

  bool get hasActiveUnicast => _active != null;

  /// Loads the persisted [ActiveUnicast] from local storage, if any.
  Future<void> load() async {
    final prefs = await _getPrefs();
    _active = null;

    final raw = prefs.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _active = ActiveUnicast.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {
        // Ignore corrupted JSON payload and start clean.
        _active = null;
      }
    }
    notifyListeners();
  }

  /// Replaces any existing main unicast with a new single [ActiveUnicast],
  /// resetting the delivered peer set for this new introduction.
  Future<ActiveUnicast> setUnicast({
    required Map<String, dynamic> drawing,
    String? batchId,
    DateTime? updatedAt,
  }) async {
    final next = ActiveUnicast(
      batchId: (batchId != null && batchId.trim().isNotEmpty)
          ? batchId.trim()
          : generateId(),
      drawing: drawing,
      updatedAt: updatedAt,
      deliveredPeerIds: const [],
    );
    _active = next;
    await _persist();
    notifyListeners();
    return next;
  }

  /// Records that [peerIds] have received the active unicast matching [batchId].
  ///
  /// Returns `true` if at least one new peer ID was added. No-ops if the active
  /// unicast has already been replaced or cleared.
  Future<bool> markPeersDelivered(
    String batchId,
    Iterable<String> peerIds,
  ) async {
    final current = _active;
    if (current == null || current.batchId != batchId) return false;

    final merged = <String>{...current.deliveredPeerIds};
    var changed = false;
    for (final rawId in peerIds) {
      final trimmed = rawId.trim();
      if (trimmed.isNotEmpty && merged.add(trimmed)) {
        changed = true;
      }
    }
    if (!changed) return false;

    _active = current.copyWith(deliveredPeerIds: merged);
    await _persist();
    notifyListeners();
    return true;
  }

  /// Clears the active main unicast so no further peers receive it until the
  /// user sets a new one.
  Future<void> clear() async {
    final hadActive = _active != null;
    _active = null;
    final prefs = await _getPrefs();
    await prefs.remove(_storageKey);
    if (hadActive) {
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    final prefs = await _getPrefs();
    final current = _active;
    if (current == null) {
      await prefs.remove(_storageKey);
      return;
    }
    await prefs.setString(_storageKey, jsonEncode(current.toJson()));
  }
}
