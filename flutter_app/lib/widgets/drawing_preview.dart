import 'package:flutter/material.dart';

import '../drawing_model.dart';
import 'drawing_canvas.dart';

/// Read-only renderer for a synced `Message.drawing` bitmap payload.
///
/// Preserves the sender's aspect ratio inside any thumbnail card or
/// full-screen modal and degrades cleanly if [rawDrawing] is not a bitmap.
class DrawingPreview extends StatelessWidget {
  final Object? rawDrawing;
  final double borderRadius;

  const DrawingPreview({
    super.key,
    required this.rawDrawing,
    this.borderRadius = 12,
  });

  @override
  Widget build(BuildContext context) {
    final payload = DrawingPayload.tryParse(rawDrawing);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2F6),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      clipBehavior: Clip.antiAlias,
      child: payload == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Unsupported drawing',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF334155),
                    fontSize: 13,
                  ),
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
