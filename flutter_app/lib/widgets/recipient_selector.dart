import 'package:flutter/material.dart';

import '../address_book_store.dart';
import '../messenger_scope.dart';
import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';

/// Pixel-styled recipient bar at the top of the Draw tab, backed by [MessengerScope].
class RecipientSelector extends StatelessWidget {
  const RecipientSelector({super.key});

  Future<void> _openPickerDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final ctrl = MessengerScope.of(dialogContext);
        final session = ctrl.session;
        final selected = ctrl.selectedRecipient;
        final contacts = session.contacts;
        final nearbyCount = session.nearbyPeers.length;
        final maxHops = session.meshConfig.maxHops;
        final peerNoun = nearbyCount == 1 ? 'peer' : 'peers';
        final px = PixelScale.of(dialogContext);

        return Material(
          type: MaterialType.transparency,
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(px(6)),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 380,
                  maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.72,
                ),
                child: PixelBox(
                  shadow: 3,
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'CHOOSE RECIPIENT',
                              style: PixelText.title,
                            ),
                          ),
                          PixelButton(
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            child: const Text('X'),
                          ),
                        ],
                      ),
                      SizedBox(height: px(4)),
                      GestureDetector(
                        key: const Key('picker_option_nearby_mesh'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          ctrl.selectRecipient(null);
                          Navigator.of(dialogContext).pop();
                        },
                        child: PixelBox(
                          pressed: selected == null,
                          color: selected == null
                              ? PixelPalette.surface
                              : PixelPalette.panel,
                          borderColor: selected == null
                              ? PixelPalette.accent
                              : PixelPalette.outline,
                          padding: const EdgeInsets.all(4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                session.activeUnicast != null
                                    ? 'MAIN UNICAST (REPLACE INTRO)'
                                    : 'MAIN UNICAST (NEARBY INTRO)',
                                style: PixelText.label,
                              ),
                              SizedBox(height: px(1)),
                              Text(
                                '$nearbyCount $peerNoun <= $maxHops hops · auto-broadcasts to new peers',
                                style: PixelText.caption,
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: px(4)),
                      const Text('ADDRESS BOOK', style: PixelText.caption),
                      SizedBox(height: px(2)),
                      if (contacts.isEmpty)
                        const Text(
                          'Address Book is empty. Receive a unicast from a nearby peer to add them.',
                          style: PixelText.caption,
                        )
                      else
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: contacts.length,
                            separatorBuilder: (_, __) =>
                                SizedBox(height: px(2)),
                            itemBuilder: (_, index) => _buildContactOption(
                              dialogContext,
                              ctrl,
                              contacts[index],
                              selected?.userId == contacts[index].userId,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildContactOption(
    BuildContext dialogContext,
    MessengerController ctrl,
    ContactEntry contact,
    bool isSelected,
  ) {
    return GestureDetector(
      key: Key('picker_option_contact_${contact.userId}'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        ctrl.selectRecipient(contact);
        Navigator.of(dialogContext).pop();
      },
      child: PixelBox(
        pressed: isSelected,
        color: isSelected ? PixelPalette.surface : PixelPalette.panel,
        borderColor: isSelected ? PixelPalette.success : PixelPalette.outline,
        padding: const EdgeInsets.all(4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(contact.displayName, style: PixelText.label),
            Text(
              contact.hasPublicKey
                  ? 'ID ${contact.shortId} · E2EE'
                  : 'ID ${contact.shortId} · awaiting key',
              style: PixelText.caption,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final session = ctrl.session;
    final selected = ctrl.selectedRecipient;
    final nearbyCount = session.nearbyPeers.length;
    final maxHops = session.meshConfig.maxHops;
    final peerNoun = nearbyCount == 1 ? 'peer' : 'peers';
    final isDirect = selected != null;
    final px = PixelScale.of(context);

    return GestureDetector(
      key: const Key('recipient_selector_button'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _openPickerDialog(context),
      child: PixelBox(
        shadow: 2,
        borderColor: isDirect ? PixelPalette.success : PixelPalette.outline,
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        child: Row(
          children: [
            ColoredBox(
              color: isDirect
                  ? PixelPalette.success
                  : (nearbyCount > 0
                      ? PixelPalette.accent
                      : PixelPalette.muted),
              child: SizedBox.square(dimension: px(5)),
            ),
            SizedBox(width: px(3)),
            Expanded(
              child: Text(
                isDirect
                    ? 'To: ${selected.displayName}'
                    : 'Main unicast · $nearbyCount $peerNoun <= $maxHops hops',
                key: const Key('nearby_target_banner'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PixelText.label,
              ),
            ),
            if (!isDirect && session.includeCloudPeersForDev) ...[
              SizedBox(width: px(2)),
              PixelBox(
                shadow: 0,
                cornerSteps: 0,
                color: PixelPalette.warning,
                borderColor: PixelPalette.warning,
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                child: Text(
                  'Dev cloud',
                  style: PixelText.caption.copyWith(
                    color: PixelPalette.paper,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            SizedBox(width: px(2)),
            if (isDirect)
              GestureDetector(
                key: const Key('clear_recipient_button'),
                behavior: HitTestBehavior.opaque,
                onTap: () => ctrl.selectRecipient(null),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Text('X', style: PixelText.label),
                ),
              )
            else
              const Text('v', style: PixelText.label),
          ],
        ),
      ),
    );
  }
}
