import 'package:ditto_live/ditto_live.dart' show ConnectionType;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../address_book_store.dart';
import '../mesh_peer_resolver.dart';
import '../messenger_session.dart';
import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';
import 'address_book_tab.dart';

/// Pixel-styled confirmation dialog before resetting local identity & contacts.
Future<bool> showPixelResetIdentityDialog(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final px = PixelScale.of(dialogContext);
      return DefaultTextStyle(
        style: PixelText.body,
        child: Material(
          type: MaterialType.transparency,
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(px(6)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: PixelBox(
                  shadow: 3,
                  borderColor: PixelPalette.danger,
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('RESET IDENTITY?', style: PixelText.title),
                      SizedBox(height: px(3)),
                      const Text(
                        'Generates a new User ID and X25519 key pair and clears your local Address Book.',
                        style: PixelText.body,
                      ),
                      SizedBox(height: px(5)),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          PixelButton(
                            onPressed: () =>
                                Navigator.of(dialogContext).pop(false),
                            child: const Text('CANCEL'),
                          ),
                          SizedBox(width: px(3)),
                          PixelButton(
                            key: const Key('confirm_reset_identity_button'),
                            color: PixelPalette.danger,
                            onPressed: () =>
                                Navigator.of(dialogContext).pop(true),
                            child: Text(
                              'RESET',
                              style: PixelText.label.copyWith(
                                color: PixelPalette.paper,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  return confirmed == true;
}

/// Mesh tab combining Address Book, nearby peers, device identity, and sync
/// settings in the Pixel UI style.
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
    final px = PixelScale.of(context);
    final gap = SizedBox(height: px(4));
    return ListView(
      key: const Key('mesh_scroll_view'),
      padding: EdgeInsets.fromLTRB(px(4), px(2), px(4), px(8)),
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
        gap,
        NearbyPeersCard(
          peers: session.nearbyPeers,
          maxHops: session.meshConfig.maxHops,
        ),
        gap,
        ThisDeviceCard(
          session: session,
          nameController: nameController,
          showSnack: showSnack,
        ),
        gap,
        SyncSettingsCard(
          session: session,
          onResetIdentity: onResetIdentity,
        ),
      ],
    );
  }
}

/// Pixel card listing discovered mesh peers within [maxHops].
class NearbyPeersCard extends StatelessWidget {
  final List<DiscoveredMeshPeer> peers;
  final int maxHops;

  const NearbyPeersCard({
    super.key,
    required this.peers,
    required this.maxHops,
  });

  static String _transportLabel(ConnectionType type) => switch (type) {
        ConnectionType.bluetooth => 'BLE',
        ConnectionType.p2pWifi => 'P2P Wi-Fi',
        ConnectionType.accessPoint => 'LAN',
        ConnectionType.webSocket => 'WebSocket',
        ConnectionType.multicast => 'Multicast',
      };

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    return PixelBox(
      shadow: 2,
      padding: const EdgeInsets.all(5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'NEARBY MESH (<= $maxHops HOPS)',
                  style: PixelText.title,
                ),
              ),
              Text(
                '${peers.length} ACTIVE',
                style: PixelText.caption.copyWith(
                  color: peers.isNotEmpty
                      ? PixelPalette.success
                      : PixelPalette.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: px(3)),
          if (peers.isEmpty)
            const Text(
              'No peers discovered in mesh range yet. Open the app on a second device with Bluetooth or Wi-Fi enabled.',
              style: PixelText.caption,
            )
          else
            for (var i = 0; i < peers.length; i++) ...[
              if (i > 0) SizedBox(height: px(2)),
              _buildPeerRow(px, peers[i]),
            ],
        ],
      ),
    );
  }

  Widget _buildPeerRow(PixelScale px, DiscoveredMeshPeer peer) {
    final transports = peer.connectionTypes.map(_transportLabel).join(', ');
    final subtitleParts = <String>[
      if (peer.deviceName.trim().isNotEmpty) peer.deviceName.trim(),
      if (transports.isNotEmpty) transports,
    ];
    final badgeColor =
        peer.isCloudFallback ? PixelPalette.warning : PixelPalette.accent;

    return PixelBox(
      shadow: 1,
      color: PixelPalette.surface,
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          ColoredBox(
            color: PixelPalette.success,
            child: SizedBox.square(dimension: px(5)),
          ),
          SizedBox(width: px(3)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  peer.displayLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PixelText.label,
                ),
                if (subtitleParts.isNotEmpty)
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PixelText.caption,
                  ),
              ],
            ),
          ),
          SizedBox(width: px(2)),
          PixelBox(
            shadow: 0,
            cornerSteps: 0,
            color: badgeColor,
            borderColor: badgeColor,
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
            child: Text(
              peer.hopBadgeLabel.toUpperCase(),
              style: PixelText.caption.copyWith(
                color: PixelPalette.paper,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pixel card for local display name, User ID copy, and X25519 key status.
class ThisDeviceCard extends StatelessWidget {
  final MessengerSession session;
  final TextEditingController nameController;
  final void Function(String text) showSnack;

  const ThisDeviceCard({
    super.key,
    required this.session,
    required this.nameController,
    required this.showSnack,
  });

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    final user = session.localUser.user;

    return PixelBox(
      shadow: 2,
      padding: const EdgeInsets.all(5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('THIS DEVICE', style: PixelText.title),
          SizedBox(height: px(3)),
          Row(
            children: [
              Expanded(
                child: PixelBox(
                  shadow: 0,
                  color: PixelPalette.paper,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: TextField(
                    key: const Key('display_name_field'),
                    controller: nameController,
                    textInputAction: TextInputAction.done,
                    maxLength: MeshPeerResolver.maxDisplayNameChars,
                    style: PixelText.body,
                    decoration: const InputDecoration(
                      hintText: 'Display name (e.g. Amber Pixel)',
                      counterText: '',
                      isDense: true,
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ),
              SizedBox(width: px(3)),
              PixelButton(
                key: const Key('save_name_button'),
                color: PixelPalette.accent,
                onPressed: () async {
                  await session.updateDisplayName(nameController.text);
                  if (!context.mounted) return;
                  FocusScope.of(context).unfocus();
                  showSnack('Saved display name');
                },
                child: Text(
                  'SAVE',
                  style: PixelText.label.copyWith(color: PixelPalette.paper),
                ),
              ),
            ],
          ),
          SizedBox(height: px(4)),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('USER ID', style: PixelText.caption),
                    Text(
                      user.id,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PixelText.body,
                    ),
                  ],
                ),
              ),
              SizedBox(width: px(3)),
              PixelButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: user.id));
                  if (!context.mounted) return;
                  showSnack('Copied User ID');
                },
                child: const Text('COPY'),
              ),
            ],
          ),
          SizedBox(height: px(3)),
          Row(
            children: [
              ColoredBox(
                color: user.publicKey != null
                    ? PixelPalette.success
                    : PixelPalette.warning,
                child: SizedBox.square(dimension: px(5)),
              ),
              SizedBox(width: px(2)),
              Expanded(
                child: Text(
                  user.publicKey != null
                      ? 'X25519 key pair advertised in Presence'
                      : 'Missing public key',
                  style: PixelText.caption,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Pixel card for radio sync toggle, dev cloud fallback, and identity reset.
class SyncSettingsCard extends StatelessWidget {
  final MessengerSession session;
  final VoidCallback onResetIdentity;

  const SyncSettingsCard({
    super.key,
    required this.session,
    required this.onResetIdentity,
  });

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    final meshConfig = session.meshConfig;

    return PixelBox(
      shadow: 2,
      padding: const EdgeInsets.all(5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('RADIO & SYNC', style: PixelText.title),
          SizedBox(height: px(3)),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('SYNC ACTIVE', style: PixelText.label),
                    Text(
                      session.isSyncActive
                          ? 'Syncing drawings with peers'
                          : 'Radio sync paused',
                      style: PixelText.caption,
                    ),
                  ],
                ),
              ),
              PixelButton(
                key: const Key('sync_active_switch'),
                color: session.isSyncActive
                    ? PixelPalette.success
                    : PixelPalette.warning,
                onPressed: () => session.setSyncActive(!session.isSyncActive),
                child: Text(
                  session.isSyncActive ? 'ON' : 'PAUSED',
                  style: PixelText.label.copyWith(color: PixelPalette.paper),
                ),
              ),
            ],
          ),
          if (meshConfig.devAllowCloudPeers) ...[
            SizedBox(height: px(3)),
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('DEV CLOUD PEERS', style: PixelText.label),
                      Text(
                        'Fallback for emulators without BLE/LAN',
                        style: PixelText.caption,
                      ),
                    ],
                  ),
                ),
                PixelButton(
                  key: const Key('dev_cloud_peers_switch'),
                  color: session.includeCloudPeersForDev
                      ? PixelPalette.accent
                      : PixelPalette.panel,
                  onPressed: () => session.setIncludeCloudPeersForDev(
                    !session.includeCloudPeersForDev,
                  ),
                  child: Text(
                    session.includeCloudPeersForDev ? 'ON' : 'OFF',
                    style: PixelText.label.copyWith(
                      color: session.includeCloudPeersForDev
                          ? PixelPalette.paper
                          : PixelPalette.ink,
                    ),
                  ),
                ),
              ],
            ),
          ],
          SizedBox(height: px(4)),
          Text(
            'MAX HOPS: ${meshConfig.maxHops} · DB: ${session.databaseId}',
            style: PixelText.caption,
          ),
          SizedBox(height: px(4)),
          PixelButton(
            key: const Key('reset_identity_button'),
            color: PixelPalette.danger,
            onPressed: onResetIdentity,
            child: Text(
              'RESET IDENTITY & ADDRESS BOOK',
              textAlign: TextAlign.center,
              style: PixelText.label.copyWith(color: PixelPalette.paper),
            ),
          ),
        ],
      ),
    );
  }
}
