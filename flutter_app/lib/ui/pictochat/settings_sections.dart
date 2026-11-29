import 'package:ditto_live/ditto_live.dart' show ConnectionType;
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';

import '../../address_book_store.dart';
import '../../mesh_peer_resolver.dart';
import '../../messenger_scope.dart';
import '../pixel_theme.dart';
import 'retro_widgets.dart';

String _transportLabel(ConnectionType type) => switch (type) {
      ConnectionType.bluetooth => 'BLE',
      ConnectionType.p2pWifi => 'P2P Wi-Fi',
      ConnectionType.accessPoint => 'LAN',
      ConnectionType.webSocket => 'WebSocket',
      ConnectionType.multicast => 'Multicast',
    };

/// 'This device' section: display name, user ID, key status, identity reset.
class DeviceSection extends StatelessWidget {
  const DeviceSection({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final user = ctrl.session.localUser.user;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: RetroField(
                key: const Key('display_name_field'),
                controller: ctrl.nameController,
                hintText: 'Your name',
                maxLength: MeshPeerResolver.maxDisplayNameChars,
                textInputAction: TextInputAction.done,
              ),
            ),
            const SizedBox(width: 8),
            RetroTextButton(
              key: const Key('save_name_button'),
              tone: RetroTone.primary,
              label: 'SAVE',
              onPressed: () async {
                await ctrl.saveDisplayName();
                if (context.mounted) {
                  FocusScope.of(context).unfocus();
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('User ID', style: PictoText.caption),
                  Text(
                    user.id,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PictoText.body,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            RetroTextButton(label: 'COPY', onPressed: ctrl.copyUserId),
          ],
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: RetroTag(
            label: user.publicKey != null ? 'E2EE key ready' : 'No key yet',
            color: user.publicKey != null
                ? PictoPalette.success
                : PictoPalette.warning,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Makes a new ID and keys, and clears your address book.',
          style: PictoText.caption,
        ),
        const SizedBox(height: 6),
        RetroTextButton(
          key: const Key('reset_identity_button'),
          label: 'RESET IDENTITY',
          tone: RetroTone.danger,
          onPressed: () async {
            final confirmed = await showRetroDialog<bool>(
              context,
              title: 'Reset identity?',
              builder: (dialogContext) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    "You'll get a new user ID and new encryption keys, and your address book gets cleared. This can't be undone.",
                    style: PictoText.body,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      RetroTextButton(
                        label: 'CANCEL',
                        onPressed: () => Navigator.of(dialogContext).pop(false),
                      ),
                      const SizedBox(width: 8),
                      RetroTextButton(
                        key: const Key('confirm_reset_identity_button'),
                        label: 'RESET',
                        tone: RetroTone.danger,
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                      ),
                    ],
                  ),
                ],
              ),
            );
            if (confirmed == true) {
              await ctrl.resetIdentity();
            }
          },
        ),
      ],
    );
  }
}

/// 'Radio' section: sync toggle, dev cloud toggle, mesh parameters.
class RadioSection extends StatelessWidget {
  const RadioSection({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final session = ctrl.session;
    final meshConfig = session.meshConfig;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Sync', style: PictoText.body),
                  Text(
                    session.isSyncActive
                        ? 'Sharing sketches with nearby peers'
                        : 'Paused. Nothing sends or arrives',
                    style: PictoText.caption,
                  ),
                ],
              ),
            ),
            RetroTextButton(
              key: const Key('sync_active_switch'),
              label: session.isSyncActive ? 'ON' : 'OFF',
              tone:
                  session.isSyncActive ? RetroTone.success : RetroTone.neutral,
              onPressed: () => session.setSyncActive(!session.isSyncActive),
            ),
          ],
        ),
        if (meshConfig.devAllowCloudPeers) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Dev cloud peers', style: PictoText.body),
                    Text(
                      'Fallback for emulators without Bluetooth or LAN',
                      style: PictoText.caption,
                    ),
                  ],
                ),
              ),
              RetroTextButton(
                key: const Key('dev_cloud_peers_switch'),
                label: session.includeCloudPeersForDev ? 'ON' : 'OFF',
                tone: session.includeCloudPeersForDev
                    ? RetroTone.success
                    : RetroTone.neutral,
                onPressed: () => session.setIncludeCloudPeersForDev(
                  !session.includeCloudPeersForDev,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        Text('Max hops: ${meshConfig.maxHops}', style: PictoText.caption),
        Text('Database: ${session.databaseId}', style: PictoText.caption),
      ],
    );
  }
}

/// 'Address book' section: saved contacts with draw / rename / remove.
class ContactsSection extends StatelessWidget {
  final VoidCallback onComposeToDraw;

  const ContactsSection({super.key, required this.onComposeToDraw});

  Future<void> _promptRename(
    BuildContext context,
    MessengerController ctrl,
    ContactEntry contact,
  ) async {
    final submitted = await showRetroDialog<String>(
      context,
      title: 'Rename ${contact.displayName}',
      builder: (_) => _NicknameDialogBody(contact: contact),
    );
    if (submitted != null) {
      await ctrl.renameContact(contact, submitted);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final contacts = ctrl.session.contacts;

    if (contacts.isEmpty) {
      return const Text(
        'People show up here once they send you a sketch.',
        style: PictoText.caption,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < contacts.length; i++) ...[
          if (i > 0) ...[
            const SizedBox(height: 6),
            Container(height: 2, color: PictoPalette.wellBorder),
            const SizedBox(height: 6),
          ],
          _ContactRow(
            contact: contacts[i],
            onDraw: () {
              ctrl.composeTo(contacts[i], announce: true);
              onComposeToDraw();
            },
            onRename: () => _promptRename(context, ctrl, contacts[i]),
            onRemove: () => ctrl.removeContact(contacts[i]),
          ),
        ],
      ],
    );
  }
}

class _ContactRow extends StatelessWidget {
  final ContactEntry contact;
  final VoidCallback onDraw;
  final VoidCallback onRename;
  final VoidCallback onRemove;

  const _ContactRow({
    required this.contact,
    required this.onDraw,
    required this.onRename,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final hasDistinctRemoteName = contact.nickname != null &&
        contact.nickname!.trim().isNotEmpty &&
        contact.name.trim().isNotEmpty &&
        contact.nickname!.trim() != contact.name.trim();

    final captionParts = <String>[
      if (hasDistinctRemoteName) contact.name.trim(),
      'ID ${contact.shortId}',
      if (!contact.hasPublicKey) 'no key',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          contact.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: PictoText.body,
        ),
        Text(
          captionParts.join(', '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: PictoText.caption,
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            RetroTextButton(
              key: Key('address_contact_${contact.userId}'),
              tone: RetroTone.primary,
              label: 'DRAW',
              onPressed: onDraw,
            ),
            const SizedBox(width: 6),
            RetroTextButton(
              key: Key('rename_contact_${contact.userId}'),
              label: 'RENAME',
              onPressed: onRename,
            ),
            const SizedBox(width: 6),
            RetroTextButton(
              key: Key('remove_contact_${contact.userId}'),
              label: 'REMOVE',
              tone: RetroTone.danger,
              onPressed: onRemove,
            ),
          ],
        ),
      ],
    );
  }
}

class _NicknameDialogBody extends StatefulWidget {
  final ContactEntry contact;

  const _NicknameDialogBody({required this.contact});

  @override
  State<_NicknameDialogBody> createState() => _NicknameDialogBodyState();
}

class _NicknameDialogBodyState extends State<_NicknameDialogBody> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.contact.nickname ?? widget.contact.name,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RetroField(
          key: const Key('contact_nickname_field'),
          controller: _controller,
          autofocus: true,
          maxLength: 48,
          hintText: widget.contact.name.isNotEmpty
              ? widget.contact.name
              : 'Peer ${widget.contact.shortId}',
        ),
        const SizedBox(height: 6),
        const Text(
          'Leave it blank to use their own name.',
          style: PictoText.caption,
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            RetroTextButton(
              label: 'CANCEL',
              onPressed: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 8),
            RetroTextButton(
              key: const Key('save_nickname_button'),
              tone: RetroTone.primary,
              label: 'SAVE',
              onPressed: () => Navigator.of(context).pop(_controller.text),
            ),
          ],
        ),
      ],
    );
  }
}

/// 'Nearby' section: discovered mesh peers with hop badges.
class NearbySection extends StatelessWidget {
  const NearbySection({super.key});

  @override
  Widget build(BuildContext context) {
    final session = MessengerScope.of(context).session;
    final peers = session.nearbyPeers;

    if (peers.isEmpty) {
      return const Text(
        'No one in range yet. Open the app on another device with Bluetooth or Wi-Fi on.',
        style: PictoText.caption,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < peers.length; i++) ...[
          if (i > 0) ...[
            const SizedBox(height: 6),
            Container(height: 2, color: PictoPalette.wellBorder),
            const SizedBox(height: 6),
          ],
          _PeerRow(peer: peers[i]),
        ],
      ],
    );
  }
}

class _PeerRow extends StatelessWidget {
  final DiscoveredMeshPeer peer;

  const _PeerRow({required this.peer});

  @override
  Widget build(BuildContext context) {
    final transports = peer.connectionTypes.map(_transportLabel).join(', ');
    final captionParts = <String>[
      if (peer.deviceName.trim().isNotEmpty) peer.deviceName.trim(),
      if (transports.isNotEmpty) transports,
    ];

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                peer.displayLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PictoText.body,
              ),
              if (captionParts.isNotEmpty)
                Text(
                  captionParts.join(', '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PictoText.caption,
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        RetroTag(
          label: peer.hopBadgeLabel,
          color: peer.isCloudFallback
              ? PictoPalette.warning
              : PictoPalette.titleBar,
        ),
      ],
    );
  }
}

/// 'Motion' section: transition steps and duration tuning.
class MotionSection extends StatelessWidget {
  final int steps;
  final int durationMs;
  final VoidCallback onDecSteps;
  final VoidCallback onIncSteps;
  final VoidCallback onDecDuration;
  final VoidCallback onIncDuration;

  const MotionSection({
    super.key,
    required this.steps,
    required this.durationMs,
    required this.onDecSteps,
    required this.onIncSteps,
    required this.onDecDuration,
    required this.onIncDuration,
  });

  @override
  Widget build(BuildContext context) {
    Widget stepRow(
      String label,
      String value,
      Key decKey,
      Key incKey,
      VoidCallback dec,
      VoidCallback inc,
    ) =>
        Row(
          children: [
            Expanded(child: Text(label, style: PictoText.body)),
            RetroTextButton(
              key: decKey,
              label: '-',
              height: 36,
              onPressed: dec,
            ),
            SizedBox(
              width: 56,
              child: Text(
                value,
                textAlign: TextAlign.center,
                style: PictoText.body,
              ),
            ),
            RetroTextButton(
              key: incKey,
              label: '+',
              height: 36,
              onPressed: inc,
            ),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        stepRow(
          'Steps',
          '$steps',
          const Key('motion_steps_dec'),
          const Key('motion_steps_inc'),
          onDecSteps,
          onIncSteps,
        ),
        const SizedBox(height: 10),
        stepRow(
          'Speed (ms)',
          '$durationMs',
          const Key('motion_ms_dec'),
          const Key('motion_ms_inc'),
          onDecDuration,
          onIncDuration,
        ),
      ],
    );
  }
}
