import 'package:flutter/widgets.dart';

import '../drawing_model.dart';
import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';
import 'drawing_canvas.dart';

/// Read-only pixel-art renderer for a synced `Message.drawing` bitmap payload.
///
/// Preserves the sender's aspect ratio inside any thumbnail card or
/// full-screen modal and degrades cleanly if [rawDrawing] is not a bitmap.
class DrawingPreview extends StatelessWidget {
  final Object? rawDrawing;
  final double borderRadius;

  const DrawingPreview({
    super.key,
    required this.rawDrawing,
    this.borderRadius = 0,
  });

  @override
  Widget build(BuildContext context) {
    final payload = DrawingPayload.tryParse(rawDrawing);
    final backgroundColor =
        payload != null ? Color(payload.palette.first) : kPaperColor;

    return PixelBox(
      shadow: 0,
      cornerSteps: 0,
      color: backgroundColor,
      padding: EdgeInsets.zero,
      child: payload == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(6),
                child: Text(
                  'Unsupported drawing',
                  textAlign: TextAlign.center,
                  style: PixelText.caption,
                ),
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final fitted = DrawingPayload.fitInside(
                  constraints.maxWidth,
                  constraints.maxHeight,
                  payload.aspectRatio,
                );
                return CustomPaint(
                  size: Size(constraints.maxWidth, constraints.maxHeight),
                  painter: BitmapPainter(
                    pixels: payload.pixels,
                    width: payload.width,
                    height: payload.height,
                    palette: payload.palette,
                    paintPaper: true,
                    targetRect: Rect.fromLTWH(
                      fitted.left,
                      fitted.top,
                      fitted.width,
                      fitted.height,
                    ),
                  ),
                );
              },
            ),
    );
  }
}
