import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Mesh routing parameters loaded from `.env` with safe fallbacks so existing
/// `.env` files continue to work without requiring extra keys.
class MeshConfig {
  static const int defaultMaxHops = 3;
  static const int minMaxHops = 1;
  static const int upperMaxHopsBound = 16;

  /// Maximum P2P hop distance in Ditto's [PresenceGraph] for unaddressed nearby
  /// unicast messages.
  final int maxHops;

  /// Whether developer-only cloud peer fallback is permitted in this build.
  /// When `false` (default), nearby unicasts strictly traverse P2P transports.
  final bool devAllowCloudPeers;

  const MeshConfig({
    this.maxHops = defaultMaxHops,
    this.devAllowCloudPeers = false,
  });

  factory MeshConfig.fromEnvMap(Map<String, String> env) {
    final rawHops = env['MESH_UNICAST_MAX_HOPS']?.trim();
    final parsedHops = rawHops != null ? int.tryParse(rawHops) : null;
    final clampedHops = (parsedHops ?? defaultMaxHops).clamp(
      minMaxHops,
      upperMaxHopsBound,
    );

    final rawCloud = env['DEV_ALLOW_CLOUD_PEERS']?.trim().toLowerCase();
    final allowCloud =
        rawCloud == 'true' || rawCloud == '1' || rawCloud == 'yes';

    return MeshConfig(
      maxHops: clampedHops,
      devAllowCloudPeers: allowCloud,
    );
  }

  factory MeshConfig.fromDotEnv() =>
      MeshConfig.fromEnvMap(dotenv.isInitialized ? dotenv.env : const {});
}
