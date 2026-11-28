import 'package:flutter/material.dart';

import '../address_book_store.dart';

/// Compact mobile recipient bar at the top of the Draw tab.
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

  Future<void> _openPickerSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final peerNoun = nearbyPeerCount == 1 ? 'peer' : 'peers';
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    'Choose recipient',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  key: const Key('picker_option_nearby_mesh'),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  selected: selectedRecipient == null,
                  leading: const Icon(
                    Icons.wifi_tethering_rounded,
                    color: Color(0xFF1D4ED8),
                  ),
                  title: Text(
                    hasActiveUnicast
                        ? 'Main unicast (replace active intro)'
                        : 'Main unicast (nearby mesh intro)',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '$nearbyPeerCount $peerNoun within $maxHops hops now · auto-broadcasts to all new peers until changed',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: selectedRecipient == null
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: Color(0xFF1D4ED8),
                        )
                      : null,
                  onTap: () {
                    onChanged(null);
                    Navigator.of(sheetContext).pop();
                  },
                ),
                if (contacts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Text(
                      'Address Book is empty. Receive a unicast from a nearby peer to add them automatically.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  )
                else ...[
                  const Divider(height: 16),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 0, 12, 4),
                    child: Text(
                      'Address Book',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: contacts.length,
                      itemBuilder: (context, index) {
                        final contact = contacts[index];
                        final isSelected =
                            selectedRecipient?.userId == contact.userId;
                        return ListTile(
                          key: Key('picker_option_contact_${contact.userId}'),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          selected: isSelected,
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor:
                                const Color(0xFF1D4ED8).withValues(alpha: 0.12),
                            child: Text(
                              contact.displayName.characters.first
                                  .toUpperCase(),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1D4ED8),
                              ),
                            ),
                          ),
                          title: Text(
                            contact.displayName,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            contact.hasPublicKey
                                ? 'ID ${contact.shortId} · end-to-end encrypted'
                                : 'ID ${contact.shortId} · awaiting public key',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: isSelected
                              ? const Icon(
                                  Icons.check_circle_rounded,
                                  color: Color(0xFF1D4ED8),
                                )
                              : null,
                          onTap: () {
                            onChanged(contact);
                            Navigator.of(sheetContext).pop();
                          },
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final peerNoun = nearbyPeerCount == 1 ? 'peer' : 'peers';
    final isDirect = selectedRecipient != null;

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isDirect ? const Color(0xFF1D4ED8) : const Color(0xFFCBD5E1),
          width: isDirect ? 1.4 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('recipient_selector_button'),
        onTap: () => _openPickerSheet(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(
                isDirect
                    ? Icons.lock_rounded
                    : Icons.wifi_tethering_rounded,
                size: 17,
                color: isDirect
                    ? const Color(0xFF059669)
                    : nearbyPeerCount > 0
                        ? const Color(0xFF1D4ED8)
                        : const Color(0xFF64748B),
              ),
              const SizedBox(width: 8),
                Expanded(
                child: Text(
                  isDirect
                      ? 'To: ${selectedRecipient!.displayName}'
                      : 'Main unicast · $nearbyPeerCount $peerNoun ≤ $maxHops hops',
                  key: const Key('nearby_target_banner'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              if (!isDirect && isDevCloudEnabled) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD97706).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Dev cloud',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ],
              if (isDirect)
                IconButton(
                  key: const Key('clear_recipient_button'),
                  tooltip: 'Switch back to Nearby mesh',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: () => onChanged(null),
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: Color(0xFF475569),
                  ),
                )
              else
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: Color(0xFF475569),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
