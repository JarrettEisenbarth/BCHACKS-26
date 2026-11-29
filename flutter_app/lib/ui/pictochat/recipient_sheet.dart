import 'package:flutter/widgets.dart';

import '../../address_book_store.dart';
import '../../messenger_scope.dart';
import '../pixel_theme.dart';
import '../retro_bevel.dart';
import '../retro_window.dart';
import 'retro_widgets.dart';

/// Display handle with a leading '@'.
String atHandle(String name) => name.startsWith('@') ? name : '@$name';

/// 'Send to' sheet: mesh broadcast row plus the address book contacts.
class PictoRecipientSheet extends StatelessWidget {
  final VoidCallback onClose;

  const PictoRecipientSheet({super.key, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final session = ctrl.session;
    final selected = ctrl.selectedRecipient;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.7;

    return Padding(
      padding: const EdgeInsets.fromLTRB(13, 8, 13, 0),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 420, maxHeight: maxHeight),
          child: RetroWindow(
            title: 'Send to',
            closeKey: const Key('pixel_recipient_close'),
            onClose: onClose,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _MeshRow(ctrl: ctrl, onClose: onClose),
                  const SizedBox(height: 10),
                  const Text('Address book', style: PictoText.caption),
                  const SizedBox(height: 6),
                  Flexible(
                    child: session.contacts.isEmpty
                        ? const Text(
                            'No contacts yet. Anyone who sends you a sketch shows up here.',
                            style: PictoText.caption,
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            padding: EdgeInsets.zero,
                            itemCount: session.contacts.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (_, i) {
                              final c = session.contacts[i];
                              return _ContactRow(
                                key: Key('pixel_pick_contact_${c.userId}'),
                                contact: c,
                                selected: selected?.userId == c.userId,
                                onTap: () {
                                  ctrl.composeTo(c, announce: true);
                                  onClose();
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MeshRow extends StatelessWidget {
  final MessengerController ctrl;
  final VoidCallback onClose;

  const _MeshRow({required this.ctrl, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final session = ctrl.session;
    final hasUnicast = session.activeUnicast != null;
    return SizedBox(
      width: double.infinity,
      child: RetroButton(
        key: const Key('pixel_pick_unicast'),
        outlineWidth: 2.2,
        lightWidth: 2.0,
        darkWidth: 2.0,
        selected: ctrl.selectedRecipient == null,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        onPressed: () {
          ctrl.selectRecipient(null);
          onClose();
        },
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('Mesh', style: PictoText.handle),
                      if (session.includeCloudPeersForDev) ...[
                        const SizedBox(width: 6),
                        const RetroTag(
                          key: Key('pixel_dev_cloud_tag'),
                          label: 'Dev cloud',
                          color: PictoPalette.warning,
                        ),
                      ],
                    ],
                  ),
                  Text(
                    'Everyone within ${session.meshConfig.maxHops} hops (${session.nearbyPeers.length} nearby)',
                    style: PictoText.caption,
                  ),
                  if (hasUnicast)
                    const Text(
                      'Broadcast is live for anyone new in range',
                      style: PictoText.caption,
                    ),
                ],
              ),
            ),
            if (hasUnicast) ...[
              const SizedBox(width: 6),
              RetroTextButton(
                key: const Key('pixel_edit_unicast'),
                label: 'EDIT',
                height: 30,
                onPressed: () {
                  ctrl.loadActiveUnicastOntoCanvas();
                  onClose();
                },
              ),
              const SizedBox(width: 6),
              RetroTextButton(
                key: const Key('pixel_clear_unicast'),
                label: 'STOP',
                height: 30,
                labelColor: PictoPalette.danger,
                onPressed: ctrl.clearActiveUnicast,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  final ContactEntry contact;
  final bool selected;
  final VoidCallback onTap;

  const _ContactRow({
    super.key,
    required this.contact,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: RetroButton(
        outlineWidth: 2.2,
        lightWidth: 2.0,
        darkWidth: 2.0,
        selected: selected,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        onPressed: onTap,
        child: Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  atHandle(contact.displayName),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PictoText.handle,
                ),
              ),
            ),
            if (!contact.hasPublicKey)
              const Text('no key', style: PictoText.caption),
          ],
        ),
      ),
    );
  }
}
