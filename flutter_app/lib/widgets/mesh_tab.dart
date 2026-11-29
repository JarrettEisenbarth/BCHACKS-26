import 'package:ditto_live/ditto_live.dart' show ConnectionType;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../address_book_store.dart';
import '../mesh_peer_resolver.dart';
import '../messenger_session.dart';
import 'address_book_tab.dart';

const _cardShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(14)),
  side: BorderSide(color: Color(0xFFCBD5E1)),
);

const _cardTitleStyle = TextStyle(
  fontSize: 15,
  fontWeight: FontWeight.w700,
  color: Color(0xFF0F172A),
);

/// Mesh tab: Address Book, nearby peers, this device's identity, and sync
/// settings.
class MeshTab extends StatelessWidget {
  final MessengerSession session;
  final TextEditingController nameController;
  final ValueChanged<ContactEntry> onComposeToContact;
  final ValueChanged<ContactEntry> onContactRemoved;
  final VoidCallback onResetIdentity;
  final void Function(String text) showSnack;

  const MeshTab({
    super.key,
    required this.session,
    required this.nameController,
    required this.onComposeToContact,
    required this.onContactRemoved,
    required this.onResetIdentity,
    required this.showSnack,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const Key('mesh_scroll_view'),
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      children: [
        AddressBookCard(
          contacts: session.contacts,
          onComposeToContact: onComposeToContact,
          onRenameContact: (contact, nickname) async {
            await session.renameContact(contact.userId, nickname);
            if (!context.mounted) return;
            showSnack('Updated contact');
          },
          onRemoveContact: (contact) async {
            await session.removeContact(contact.userId);
            if (!context.mounted) return;
            onContactRemoved(contact);
            showSnack('Removed ${contact.displayName}');
          },
        ),
        const SizedBox(height: 12),
        _NearbyPeersCard(
          peers: session.nearbyPeers,
          maxHops: session.meshConfig.maxHops,
        ),
        const SizedBox(height: 12),
        _ThisDeviceCard(
          session: session,
          nameController: nameController,
          showSnack: showSnack,
        ),
        const SizedBox(height: 12),
        _SyncSettingsCard(
          session: session,
          onResetIdentity: onResetIdentity,
        ),
      ],
    );
  }
}

class _NearbyPeersCard extends StatelessWidget {
  final List<DiscoveredMeshPeer> peers;
  final int maxHops;

  const _NearbyPeersCard({required this.peers, required this.maxHops});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: _cardShape,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Nearby mesh peers (≤ $maxHops hops)',
                    style: _cardTitleStyle,
                  ),
                ),
                Text(
                  '${peers.length} active',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: peers.isNotEmpty
                        ? const Color(0xFF059669)
                        : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (peers.isEmpty)
              const Text(
                'No peers discovered in mesh range yet. Open the app on a second device with Bluetooth or Wi-Fi enabled.',
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                ),
              )
            else
              for (var i = 0; i < peers.length; i++) ...[
                if (i > 0) const Divider(height: 16),
                _NearbyPeerRow(peer: peers[i]),
              ],
          ],
        ),
      ),
    );
  }
}

class _ThisDeviceCard extends StatelessWidget {
  final MessengerSession session;
  final TextEditingController nameController;
  final void Function(String text) showSnack;

  const _ThisDeviceCard({
    required this.session,
    required this.nameController,
    required this.showSnack,
  });

  @override
  Widget build(BuildContext context) {
    final user = session.localUser.user;

    return Material(
      color: Colors.white,
      shape: _cardShape,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('This device', style: _cardTitleStyle),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('display_name_field'),
                    controller: nameController,
                    textInputAction: TextInputAction.done,
                    maxLength: MeshPeerResolver.maxDisplayNameChars,
                    decoration: InputDecoration(
                      labelText: 'Display name',
                      hintText: 'e.g. Amber Pixel',
                      counterText: '',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('save_name_button'),
                  onPressed: () async {
                    await session.updateDisplayName(nameController.text);
                    if (!context.mounted) return;
                    FocusScope.of(context).unfocus();
                    showSnack('Saved display name');
                  },
                  child: const Text('Save name'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'User ID',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 2),
                      SelectableText(
                        user.id,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Copy User ID',
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: user.id));
                    if (!context.mounted) return;
                    showSnack('Copied User ID');
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  user.publicKey != null
                      ? Icons.verified_user_outlined
                      : Icons.warning_amber_rounded,
                  size: 16,
                  color: user.publicKey != null
                      ? const Color(0xFF059669)
                      : const Color(0xFFD97706),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    user.publicKey != null
                        ? 'X25519 key pair advertised in Presence'
                        : 'Missing public key',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncSettingsCard extends StatelessWidget {
  final MessengerSession session;
  final VoidCallback onResetIdentity;

  const _SyncSettingsCard({
    required this.session,
    required this.onResetIdentity,
  });

  @override
  Widget build(BuildContext context) {
    final meshConfig = session.meshConfig;

    return Material(
      color: Colors.white,
      shape: _cardShape,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            key: const Key('sync_active_switch'),
            title: const Text(
              'Sync Active',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0F172A),
              ),
            ),
            subtitle: Text(
              session.isSyncActive
                  ? 'Syncing drawings with peers'
                  : 'Radio sync paused',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF64748B),
              ),
            ),
            value: session.isSyncActive,
            onChanged: session.setSyncActive,
          ),
          if (meshConfig.devAllowCloudPeers) ...[
            const Divider(height: 1),
            SwitchListTile(
              key: const Key('dev_cloud_peers_switch'),
              title: const Text(
                'Include Cloud Peers (Dev Only)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                ),
              ),
              subtitle: const Text(
                'Fallback for emulators without BLE or LAN P2P',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                ),
              ),
              value: session.includeCloudPeersForDev,
              onChanged: session.setIncludeCloudPeersForDev,
            ),
          ],
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Max nearby unicast hops: ${meshConfig.maxHops}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Database ID: ${session.databaseId}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const Key('reset_identity_button'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFE11D48),
                    side: const BorderSide(color: Color(0xFFFDA4AF)),
                  ),
                  onPressed: onResetIdentity,
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Reset identity & Address Book'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NearbyPeerRow extends StatelessWidget {
  final DiscoveredMeshPeer peer;

  const _NearbyPeerRow({required this.peer});

  static String _transportLabel(ConnectionType type) => switch (type) {
        ConnectionType.bluetooth => 'BLE',
        ConnectionType.p2pWifi => 'P2P Wi-Fi',
        ConnectionType.accessPoint => 'LAN',
        ConnectionType.webSocket => 'WebSocket',
        ConnectionType.multicast => 'Multicast',
      };

  @override
  Widget build(BuildContext context) {
    final transports = peer.connectionTypes.map(_transportLabel).join(', ');
    final subtitleParts = <String>[
      if (peer.deviceName.trim().isNotEmpty) peer.deviceName.trim(),
      if (transports.isNotEmpty) transports,
    ];

    return Row(
      children: [
        const Icon(
          Icons.smartphone_rounded,
          size: 18,
          color: Color(0xFF1D4ED8),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                peer.displayLabel,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                ),
              ),
              if (subtitleParts.isNotEmpty)
                Text(
                  subtitleParts.join(' · '),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: peer.isCloudFallback
                ? const Color(0xFFD97706).withValues(alpha: 0.14)
                : const Color(0xFF1D4ED8).withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            peer.hopBadgeLabel,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: peer.isCloudFallback
                  ? const Color(0xFFB45309)
                  : const Color(0xFF1D4ED8),
            ),
          ),
        ),
      ],
    );
  }
}
