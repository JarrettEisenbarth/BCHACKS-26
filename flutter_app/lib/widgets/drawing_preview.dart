import 'package:flutter/material.dart';

import '../drawing_model.dart';
import 'drawing_canvas.dart';

/// Read-only renderer for a synced `Message.drawing` payload.
///
/// Preserves the sender's canvas aspect ratio inside any thumbnail card or
/// full-screen modal and degrades cleanly if [rawDrawing] is non-sketch data.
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
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  rawDrawing?.toString() ?? 'Empty message',
                  textAlign: TextAlign.center,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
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
                final sheetRect = Rect.fromLTWH(
                  fitted.left,
                  fitted.top,
                  fitted.width,
                  fitted.height,
                );
                return CustomPaint(
                  painter: _PreviewSheetPainter(
                    strokes: payload.strokes,
                    sheetRect: sheetRect,
                  ),
                  size: Size(constraints.maxWidth, constraints.maxHeight),
                );
              },
            ),
    );
  }
}

class _PreviewSheetPainter extends CustomPainter {
  final List<DrawingStroke> strokes;
  final Rect sheetRect;

  const _PreviewSheetPainter({
    required this.strokes,
    required this.sheetRect,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (sheetRect.width <= 0 || sheetRect.height <= 0) return;

    final paperPaint = Paint()
      ..color = const Color(0xFFFAFBFD)
      ..style = PaintingStyle.fill;
    canvas.drawRect(sheetRect, paperPaint);

    canvas.save();
    canvas.clipRect(sheetRect);
    SketchStrokePainter(
      strokes: strokes,
      showDotGrid: false,
      targetRect: sheetRect,
    ).paint(canvas, size);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PreviewSheetPainter oldDelegate) =>
      oldDelegate.strokes != strokes || oldDelegate.sheetRect != sheetRect;
}
