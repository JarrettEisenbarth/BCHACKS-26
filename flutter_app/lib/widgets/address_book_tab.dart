import 'package:flutter/material.dart';

import '../address_book_store.dart';

/// Card section displaying automatically discovered contacts in the Address Book
/// with quick-address, nickname editing, and contact removal actions.
class AddressBookCard extends StatelessWidget {
  final List<ContactEntry> contacts;
  final ValueChanged<ContactEntry> onComposeToContact;
  final Future<void> Function(ContactEntry contact, String? nickname)
      onRenameContact;
  final Future<void> Function(ContactEntry contact) onRemoveContact;

  const AddressBookCard({
    super.key,
    required this.contacts,
    required this.onComposeToContact,
    required this.onRenameContact,
    required this.onRemoveContact,
  });

  Future<void> _promptRename(BuildContext context, ContactEntry contact) async {
    final submitted = await showDialog<String>(
      context: context,
      builder: (_) => _ContactNicknameDialog(contact: contact),
    );
    if (submitted == null) return;
    await onRenameContact(contact, submitted);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Address Book',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
                Text(
                  '${contacts.length} saved',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (contacts.isEmpty)
              const Text(
                'Peers are added here automatically when you receive a unicast sketch from them.',
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                ),
              )
            else
              for (var i = 0; i < contacts.length; i++) ...[
                if (i > 0) const Divider(height: 16),
                _ContactRow(
                  contact: contacts[i],
                  onCompose: () => onComposeToContact(contacts[i]),
                  onRename: () => _promptRename(context, contacts[i]),
                  onRemove: () => onRemoveContact(contacts[i]),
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
  final VoidCallback onCompose;
  final VoidCallback onRename;
  final VoidCallback onRemove;

  const _ContactRow({
    required this.contact,
    required this.onCompose,
    required this.onRename,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final hasDistinctRemoteName = contact.nickname != null &&
        contact.nickname!.trim().isNotEmpty &&
        contact.name.trim().isNotEmpty &&
        contact.nickname!.trim() != contact.name.trim();

    final subtitleParts = <String>[
      if (hasDistinctRemoteName) contact.name.trim(),
      'ID ${contact.shortId}',
      contact.hasPublicKey ? 'Key saved' : 'No key yet',
    ];

    return Row(
      children: [
        CircleAvatar(
          radius: 17,
          backgroundColor: const Color(0xFF1D4ED8).withValues(alpha: 0.12),
          child: Text(
            contact.displayName.characters.first.toUpperCase(),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1D4ED8),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                contact.displayName,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                ),
              ),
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
        IconButton(
          key: Key('address_contact_${contact.userId}'),
          tooltip: 'Draw to ${contact.displayName}',
          visualDensity: VisualDensity.compact,
          onPressed: onCompose,
          icon: const Icon(
            Icons.brush_rounded,
            size: 19,
            color: Color(0xFF1D4ED8),
          ),
        ),
        IconButton(
          key: Key('rename_contact_${contact.userId}'),
          tooltip: 'Edit nickname',
          visualDensity: VisualDensity.compact,
          onPressed: onRename,
          icon: const Icon(
            Icons.edit_outlined,
            size: 19,
            color: Color(0xFF475569),
          ),
        ),
        IconButton(
          key: Key('remove_contact_${contact.userId}'),
          tooltip: 'Remove contact',
          visualDensity: VisualDensity.compact,
          onPressed: onRemove,
          icon: const Icon(
            Icons.delete_outline_rounded,
            size: 19,
            color: Color(0xFFE11D48),
          ),
        ),
      ],
    );
  }
}

class _ContactNicknameDialog extends StatefulWidget {
  final ContactEntry contact;

  const _ContactNicknameDialog({required this.contact});

  @override
  State<_ContactNicknameDialog> createState() => _ContactNicknameDialogState();
}

class _ContactNicknameDialogState extends State<_ContactNicknameDialog> {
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
    return AlertDialog(
      title: const Text('Contact nickname'),
      content: TextField(
        key: const Key('contact_nickname_field'),
        controller: _controller,
        autofocus: true,
        maxLength: 48,
        decoration: InputDecoration(
          labelText: 'Local nickname',
          hintText: widget.contact.name.isNotEmpty
              ? widget.contact.name
              : 'Peer ${widget.contact.shortId}',
          helperText: 'Leave blank to use peer display name',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('save_nickname_button'),
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
