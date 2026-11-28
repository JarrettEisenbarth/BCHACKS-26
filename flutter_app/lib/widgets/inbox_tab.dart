import 'package:flutter/material.dart';

import '../address_book_store.dart';
import '../message.dart';
import '../messenger_session.dart';
import 'drawing_preview.dart';

enum InboxFilter { all, received, sent }

/// Dedicated Inbox tab rendering incoming and sent sketches, handling async
/// E2EE decryption, security mode badges (`Encrypted` vs `Nearby`), swipe
/// deletion, and one-tap Reply to Address Book peers.
class InboxTab extends StatefulWidget {
  final MessengerSession session;
  final Set<String> dismissedIds;
  final Set<String> dismissedBatchIds;
  final ValueChanged<Message> onDismissMessage;
  final ValueChanged<ContactEntry> onReplyToContact;
  final String Function(Message message) describeHeader;

  const InboxTab({
    super.key,
    required this.session,
    required this.dismissedIds,
    required this.dismissedBatchIds,
    required this.onDismissMessage,
    required this.onReplyToContact,
    required this.describeHeader,
  });

  @override
  State<InboxTab> createState() => _InboxTabState();
}

class _InboxTabState extends State<InboxTab> {
  InboxFilter _filter = InboxFilter.all;

  bool _isDismissed(Message m) =>
      (m.id != null && widget.dismissedIds.contains(m.id)) ||
      (m.batchId != null && widget.dismissedBatchIds.contains(m.batchId));

  static String _formatTimestamp(DateTime utcTime) {
    final local = utcTime.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final ss = local.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  Future<void> _openMessageDetail(Message message) async {
    final myId = widget.session.localUser.id;
    if (!message.seen && message.senderId != myId && message.id != null) {
      await widget.session.markMessageSeen(message.id!);
    }
    if (!mounted) return;

    final headerLabel = widget.describeHeader(message);
    final replyContact = message.senderId != myId
        ? widget.session.getContact(message.senderId)
        : null;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * 0.68,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    headerLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _SecurityModePill(encrypted: message.encrypted),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _formatTimestamp(message.timestamp),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (replyContact != null)
                        TextButton.icon(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            widget.onReplyToContact(replyContact);
                          },
                          icon: const Icon(Icons.reply_rounded, size: 18),
                          label: const Text('Reply'),
                        ),
                      IconButton(
                        tooltip: 'Close preview',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _DecryptedDrawingView(
                      session: widget.session,
                      message: message,
                      borderRadius: 16,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final myId = widget.session.localUser.id;
    final filtered = widget.session.messages
        .where((m) => !_isDismissed(m))
        .where((m) {
      return switch (_filter) {
        InboxFilter.all => true,
        InboxFilter.received => m.senderId != myId,
        InboxFilter.sent => m.senderId == myId,
      };
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: SegmentedButton<InboxFilter>(
            segments: const [
              ButtonSegment(value: InboxFilter.all, label: Text('All')),
              ButtonSegment(
                value: InboxFilter.received,
                label: Text('Received'),
              ),
              ButtonSegment(value: InboxFilter.sent, label: Text('Sent')),
            ],
            selected: {_filter},
            onSelectionChanged: (selection) =>
                setState(() => _filter = selection.first),
            showSelectedIcon: false,
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.draw_outlined,
                          size: 40,
                          color: Color(0xFF64748B),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _filter == InboxFilter.received
                              ? 'No received sketches yet'
                              : 'No sketches yet',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Set your main unicast introduction for new peers or pick a saved contact to exchange encrypted sketches.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) =>
                      _buildMessageCard(filtered[index]),
                ),
        ),
      ],
    );
  }

  Widget _buildMessageCard(Message message) {
    final myId = widget.session.localUser.id;
    final isOutgoing = message.senderId == myId;
    final isUnread = !isOutgoing && !message.seen;
    final cardId = message.id ??
        '${message.senderId}-${message.timestamp.microsecondsSinceEpoch}';
    final replyContact =
        !isOutgoing ? widget.session.getContact(message.senderId) : null;

    final card = Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isUnread ? const Color(0xFF1D4ED8) : const Color(0xFFCBD5E1),
          width: isUnread ? 1.5 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('message_card_$cardId'),
        onTap: () => _openMessageDetail(message),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (isUnread) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF1D4ED8),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Icon(
                    isOutgoing
                        ? Icons.north_east_rounded
                        : Icons.south_west_rounded,
                    size: 16,
                    color: isOutgoing
                        ? const Color(0xFF64748B)
                        : const Color(0xFF059669),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.describeHeader(message),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            isUnread ? FontWeight.w700 : FontWeight.w600,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _SecurityModePill(
                    key: Key(
                      message.encrypted
                          ? 'badge_encrypted_$cardId'
                          : 'badge_nearby_$cardId',
                    ),
                    encrypted: message.encrypted,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _formatTimestamp(message.timestamp),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 164,
                child: _DecryptedDrawingView(
                  session: widget.session,
                  message: message,
                  borderRadius: 10,
                ),
              ),
              if (replyContact != null) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    key: Key('reply_message_$cardId'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                    ),
                    onPressed: () => widget.onReplyToContact(replyContact),
                    icon: const Icon(Icons.reply_rounded, size: 16),
                    label: Text(
                      'Reply to ${replyContact.displayName}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (message.id == null) return card;

    return Dismissible(
      key: Key('dismiss_message_${message.id}'),
      background: _buildDeleteBackground(Alignment.centerLeft),
      secondaryBackground: _buildDeleteBackground(Alignment.centerRight),
      onDismissed: (_) => widget.onDismissMessage(message),
      child: card,
    );
  }

  Widget _buildDeleteBackground(Alignment alignment) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: const Color(0xFFE11D48),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
    );
  }
}

class _SecurityModePill extends StatelessWidget {
  final bool encrypted;

  const _SecurityModePill({super.key, required this.encrypted});

  @override
  Widget build(BuildContext context) {
    final fg = encrypted ? const Color(0xFF059669) : const Color(0xFF475569);
    final bg = encrypted
        ? const Color(0xFF059669).withValues(alpha: 0.12)
        : const Color(0xFF64748B).withValues(alpha: 0.10);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            encrypted ? Icons.lock_rounded : Icons.wifi_tethering_rounded,
            size: 11,
            color: fg,
          ),
          const SizedBox(width: 4),
          Text(
            encrypted ? 'Encrypted' : 'Nearby',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _DecryptedDrawingView extends StatelessWidget {
  final MessengerSession session;
  final Message message;
  final double borderRadius;

  const _DecryptedDrawingView({
    required this.session,
    required this.message,
    required this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    if (!message.encrypted) {
      return DrawingPreview(
        rawDrawing: message.drawing,
        borderRadius: borderRadius,
      );
    }

    return FutureBuilder<Object>(
      future: session.resolveDrawingPayload(message),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: const Color(0xFFE11D48).withValues(alpha: 0.35),
              ),
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(12),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.gpp_bad_outlined,
                  size: 18,
                  color: Color(0xFFE11D48),
                ),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Could not decrypt sketch for this device',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF9F1239),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        if (!snapshot.hasData) {
          return Container(
            decoration: BoxDecoration(
              color: const Color(0xFFEEF2F6),
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            alignment: Alignment.center,
            child: const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }

        return DrawingPreview(
          rawDrawing: snapshot.data,
          borderRadius: borderRadius,
        );
      },
    );
  }
}
