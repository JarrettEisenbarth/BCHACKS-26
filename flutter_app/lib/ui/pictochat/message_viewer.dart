import 'package:flutter/material.dart';

import '../../address_book_store.dart';
import '../../message.dart';
import '../../message_timestamp_formatter.dart';
import '../../messenger_scope.dart';
import '../../widgets/inbox_tab.dart' show DecryptedDrawingView;
import '../pixel_theme.dart';
import '../retro_bevel.dart';
import 'inbox_screen.dart';

/// Full-screen retro window viewer opened when maximizing an inbox message.
class MessageViewerScreen extends StatelessWidget {
  final String title;
  final Message message;
  final ContactEntry? replyContact;
  final VoidCallback? onReply;

  const MessageViewerScreen({
    super.key,
    required this.title,
    required this.message,
    this.replyContact,
    this.onReply,
  });

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final cardId =
        message.id ?? '${message.senderId}_${message.timestamp.toIso8601String()}';
    final timestamp =
        MessageTimestampFormatter.formatDiscordTimestamp(message.timestamp);

    return Scaffold(
      backgroundColor: PictoPalette.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: RetroWindow(
            title: title,
            closeKey: const Key('viewer_close'),
            onClose: () => Navigator.of(context).pop(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: DecryptedDrawingView(
                      session: ctrl.session,
                      message: message,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                  decoration: const BoxDecoration(
                    color: PictoPalette.face,
                    border: Border(
                      top: BorderSide(color: PictoPalette.wellBorder, width: 2),
                    ),
                  ),
                  child: Row(
                    children: [
                      _BadgePill(
                        key: Key(
                          message.encrypted
                              ? 'badge_encrypted_$cardId'
                              : 'badge_nearby_$cardId',
                        ),
                        label: message.encrypted ? 'E2EE' : 'NEARBY',
                        color: message.encrypted
                            ? PixelPalette.success
                            : PixelPalette.muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          timestamp,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Minecraft',
                            fontSize: 10,
                            color: PictoPalette.outline,
                          ),
                        ),
                      ),
                      if (onReply != null) ...[
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 36,
                          width: 108,
                          child: RetroButton(
                            key: Key('reply_message_$cardId'),
                            outlineWidth: 2.2,
                            lightWidth: 2.0,
                            darkWidth: 2.0,
                            onPressed: onReply,
                            child: const Text(
                              'REPLY',
                              style: TextStyle(
                                fontFamily: 'Dogica',
                                fontSize: 12,
                                color: PictoPalette.outline,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  final String label;
  final Color color;

  const _BadgePill({
    super.key,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        border: Border.all(color: PictoPalette.outline, width: 1.5),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: 'Minecraft',
          fontSize: 9.5,
          color: PictoPalette.white,
        ),
      ),
    );
  }
}
