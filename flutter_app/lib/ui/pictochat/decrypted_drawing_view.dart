import 'package:flutter/widgets.dart';

import '../../message.dart';
import '../../messenger_session.dart';
import '../../widgets/drawing_preview.dart';
import '../pixel_theme.dart';

/// Async-decrypting drawing preview for E2EE messages with retro loading and
/// error states.
class DecryptedDrawingView extends StatelessWidget {
  final MessengerSession session;
  final Message message;
  final bool compactError;

  const DecryptedDrawingView({
    super.key,
    required this.session,
    required this.message,
    this.compactError = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!message.encrypted) {
      return DrawingPreview(rawDrawing: message.drawing);
    }

    return FutureBuilder<Object>(
      future: session.resolveDrawingPayload(message),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return ColoredBox(
            color: PictoPalette.well,
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: PictoPalette.danger, width: 2),
              ),
              child: Center(
                child: Text(
                  compactError
                      ? 'ERR'
                      : 'Could not decrypt sketch for this device',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Minecraft',
                    fontSize: 12,
                    color: PictoPalette.danger,
                    height: 1.25,
                  ),
                ),
              ),
            ),
          );
        }

        if (!snapshot.hasData) {
          return const ColoredBox(
            color: PictoPalette.well,
            child: Center(child: Text('...', style: PictoText.caption)),
          );
        }

        return DrawingPreview(rawDrawing: snapshot.data);
      },
    );
  }
}
