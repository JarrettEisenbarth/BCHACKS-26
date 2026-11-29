import 'package:flutter/material.dart';

import '../address_book_store.dart';
import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';

/// Pixel-styled recipient bar at the top of the Draw tab.
///
/// Defaults to **Main unicast** (an introduction sketch automatically broadcast
/// to all current and future nearby mesh peers until changed) and allows
/// choosing any saved peer from the Address Book for direct encrypted sketches.
class RecipientSelector extends StatelessWidget {
  final ContactEntry? selectedRecipient;
  final List<ContactEntry> contacts;
  final int nearbyPeerCount;
  final int maxHops;
  final bool isDevCloudEnabled;
  final bool hasActiveUnicast;
  final ValueChanged<ContactEntry?> onChanged;

  const RecipientSelector({
    super.key,
    required this.selectedRecipient,
    required this.contacts,
    required this.nearbyPeerCount,
    required this.maxHops,
    required this.isDevCloudEnabled,
    this.hasActiveUnicast = false,
    required this.onChanged,
  });

  Future<void> _openPickerDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final px = PixelScale.of(dialogContext);
        final peerNoun = nearbyPeerCount == 1 ? 'peer' : 'peers';
        return DefaultTextStyle(
          style: PixelText.body,
          child: Material(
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
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
                              child: const Text('X'),
                            ),
                          ],
                        ),
                        SizedBox(height: px(4)),
                        GestureDetector(
                          key: const Key('picker_option_nearby_mesh'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            onChanged(null);
                            Navigator.of(dialogContext).pop();
                          },
                          child: PixelBox(
                            pressed: selectedRecipient == null,
                            color: selectedRecipient == null
                                ? PixelPalette.surface
                                : PixelPalette.panel,
                            borderColor: selectedRecipient == null
                                ? PixelPalette.accent
                                : PixelPalette.outline,
                            padding: const EdgeInsets.all(4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  hasActiveUnicast
                                      ? 'MAIN UNICAST (REPLACE INTRO)'
                                      : 'MAIN UNICAST (NEARBY INTRO)',
                                  style: PixelText.label,
                                ),
                                SizedBox(height: px(1)),
                                Text(
                                  '$nearbyPeerCount $peerNoun <= $maxHops hops · auto-broadcasts to new peers',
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
                              itemBuilder: (context, index) {
                                final contact = contacts[index];
                                final isSelected =
                                    selectedRecipient?.userId == contact.userId;
                                return GestureDetector(
                                  key: Key(
                                    'picker_option_contact_${contact.userId}',
                                  ),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    onChanged(contact);
                                    Navigator.of(dialogContext).pop();
                                  },
                                  child: PixelBox(
                                    pressed: isSelected,
                                    color: isSelected
                                        ? PixelPalette.surface
                                        : PixelPalette.panel,
                                    borderColor: isSelected
                                        ? PixelPalette.success
                                        : PixelPalette.outline,
                                    padding: const EdgeInsets.all(4),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          contact.displayName,
                                          style: PixelText.label,
                                        ),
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
                              },
                            ),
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
  }

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    final peerNoun = nearbyPeerCount == 1 ? 'peer' : 'peers';
    final isDirect = selectedRecipient != null;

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
                  : (nearbyPeerCount > 0
                      ? PixelPalette.accent
                      : PixelPalette.muted),
              child: SizedBox.square(dimension: px(5)),
            ),
            SizedBox(width: px(3)),
            Expanded(
              child: Text(
                isDirect
                    ? 'To: ${selectedRecipient!.displayName}'
                    : 'Main unicast · $nearbyPeerCount $peerNoun <= $maxHops hops',
                key: const Key('nearby_target_banner'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PixelText.label,
              ),
            ),
            if (!isDirect && isDevCloudEnabled) ...[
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
                onTap: () => onChanged(null),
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
