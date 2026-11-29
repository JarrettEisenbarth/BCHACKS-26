import 'package:flutter/material.dart';

import '../../address_book_store.dart';
import '../../message.dart';
import '../../message_timestamp_formatter.dart';
import '../../messenger_scope.dart';
import '../pixel_theme.dart';
import '../retro_bevel.dart';
import '../retro_window.dart';
import 'decrypted_drawing_view.dart';
import 'retro_widgets.dart';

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
                    child: ClipRect(
                      child: InteractiveViewer(
                        key: const Key('viewer_zoom'),
                        minScale: 1,
                        maxScale: 8,
                        child: DecryptedDrawingView(
                          session: ctrl.session,
                          message: message,
                        ),
                      ),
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
                      RetroTag(
                        key: Key(
                          message.encrypted
                              ? 'badge_encrypted_$cardId'
                              : 'badge_nearby_$cardId',
                        ),
                        label: message.encrypted ? 'E2EE' : 'NEARBY',
                        color: message.encrypted
                            ? PictoPalette.success
                            : PictoPalette.wellBorder,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          timestamp,
                          key: const Key('viewer_timestamp'),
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
                              style: PictoText.smallButton,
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
