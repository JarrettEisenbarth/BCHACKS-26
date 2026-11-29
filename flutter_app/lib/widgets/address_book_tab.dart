import 'package:flutter/material.dart';

import '../address_book_store.dart';
import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';

/// Pixel-styled card displaying automatically discovered contacts in the
/// Address Book with quick-address, nickname editing, and removal actions.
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
    final px = PixelScale.of(context);
    return PixelBox(
      shadow: 2,
      padding: const EdgeInsets.all(5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('ADDRESS BOOK', style: PixelText.title),
              ),
              Text('${contacts.length} SAVED', style: PixelText.caption),
            ],
          ),
          SizedBox(height: px(3)),
          if (contacts.isEmpty)
            const Text(
              'Peers are added automatically when you receive a sketch from them.',
              style: PixelText.caption,
            )
          else
            for (var i = 0; i < contacts.length; i++) ...[
              if (i > 0) SizedBox(height: px(3)),
              _ContactRow(
                contact: contacts[i],
                onCompose: () => onComposeToContact(contacts[i]),
                onRename: () => _promptRename(context, contacts[i]),
                onRemove: () => onRemoveContact(contacts[i]),
              ),
            ],
        ],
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
    final px = PixelScale.of(context);
    final hasDistinctRemoteName = contact.nickname != null &&
        contact.nickname!.trim().isNotEmpty &&
        contact.name.trim().isNotEmpty &&
        contact.nickname!.trim() != contact.name.trim();

    final subtitleParts = <String>[
      if (hasDistinctRemoteName) contact.name.trim(),
      'ID ${contact.shortId}',
      contact.hasPublicKey ? 'E2EE KEY' : 'NO KEY',
    ];

    final initial = contact.displayName.trim().isEmpty
        ? '?'
        : contact.displayName.trim().characters.first.toUpperCase();

    return PixelBox(
      shadow: 1,
      color: PixelPalette.surface,
      padding: const EdgeInsets.all(4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PixelBox(
                shadow: 0,
                cornerSteps: 0,
                color: PixelPalette.accent,
                borderColor: PixelPalette.accent,
                padding: EdgeInsets.zero,
                child: SizedBox.square(
                  dimension: px(16),
                  child: Center(
                    child: Text(
                      initial,
                      style:
                          PixelText.label.copyWith(color: PixelPalette.paper),
                    ),
                  ),
                ),
              ),
              SizedBox(width: px(3)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contact.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PixelText.label,
                    ),
                    Text(
                      subtitleParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PixelText.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: px(3)),
          Wrap(
            spacing: px(2),
            runSpacing: px(2),
            children: [
              PixelButton(
                key: Key('address_contact_${contact.userId}'),
                color: PixelPalette.accent,
                onPressed: onCompose,
                child: Text(
                  'DRAW',
                  style: PixelText.label.copyWith(color: PixelPalette.paper),
                ),
              ),
              PixelButton(
                key: Key('rename_contact_${contact.userId}'),
                onPressed: onRename,
                child: const Text('NAME'),
              ),
              PixelButton(
                key: Key('remove_contact_${contact.userId}'),
                color: PixelPalette.danger,
                onPressed: onRemove,
                child: Text(
                  'DEL',
                  style: PixelText.label.copyWith(color: PixelPalette.paper),
                ),
              ),
            ],
          ),
        ],
      ),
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
    final px = PixelScale.of(context);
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
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('CONTACT NICKNAME', style: PixelText.title),
                    SizedBox(height: px(4)),
                    PixelBox(
                      shadow: 0,
                      color: PixelPalette.paper,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: TextField(
                        key: const Key('contact_nickname_field'),
                        controller: _controller,
                        autofocus: true,
                        maxLength: 48,
                        style: PixelText.body,
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          counterText: '',
                          hintText: widget.contact.name.isNotEmpty
                              ? widget.contact.name
                              : 'Peer ${widget.contact.shortId}',
                        ),
                      ),
                    ),
                    SizedBox(height: px(2)),
                    const Text(
                      'Leave blank to use peer display name',
                      style: PixelText.caption,
                    ),
                    SizedBox(height: px(4)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        PixelButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('CANCEL'),
                        ),
                        SizedBox(width: px(3)),
                        PixelButton(
                          key: const Key('save_nickname_button'),
                          color: PixelPalette.accent,
                          onPressed: () =>
                              Navigator.of(context).pop(_controller.text),
                          child: Text(
                            'SAVE',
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
  }
}
