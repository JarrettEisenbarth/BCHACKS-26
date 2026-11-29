import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'pixel_theme.dart';

/// Renders a rounded rectangle quantized onto a square pixel grid, reproducing
/// the Figma `ShaderEffect` pixelate filter (`size: 5`, `pixelShape: rect`,
/// `knockout: true`, `dissolve: 0`) cell-for-cell on Flutter.
class PixelatedRoundedPanel extends StatelessWidget {
  final double width;
  final double height;
  final double radius;
  final double borderWidth;
  final double cellSize;
  final Color fillColor;
  final Color borderColor;
  final Widget? child;

  const PixelatedRoundedPanel({
    super.key,
    required this.width,
    required this.height,
    this.radius = 35,
    this.borderWidth = 8,
    this.cellSize = 5,
    this.fillColor = PictoPalette.screen,
    this.borderColor = PictoPalette.bezel,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _PixelatedRoundedPanelPainter(
          radius: radius,
          borderWidth: borderWidth,
          cellSize: cellSize,
          fillColor: fillColor,
          borderColor: borderColor,
        ),
        child: child,
      ),
    );
  }
}

class _PixelatedRoundedPanelPainter extends CustomPainter {
  final double radius;
  final double borderWidth;
  final double cellSize;
  final Color fillColor;
  final Color borderColor;

  const _PixelatedRoundedPanelPainter({
    required this.radius,
    required this.borderWidth,
    required this.cellSize,
    required this.fillColor,
    required this.borderColor,
  });

  /// Signed distance to a rounded box centered at origin with half-extents
  /// (hx, hy) and corner radius [r]. Negative = inside.
  static double _sdRoundedBox(
    double px,
    double py,
    double hx,
    double hy,
    double r,
  ) {
    final qx = px.abs() - hx + r;
    final qy = py.abs() - hy + r;
    final outDist = math.sqrt(
      math.pow(math.max(qx, 0.0), 2) + math.pow(math.max(qy, 0.0), 2),
    );
    final inDist = math.min(math.max(qx, qy), 0.0);
    return outDist + inDist - r;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || cellSize <= 0) return;
    final hx = size.width / 2;
    final hy = size.height / 2;
    final r = radius.clamp(0.0, math.min(hx, hy)).toDouble();
    final innerHx = math.max(0.0, hx - borderWidth);
    final innerHy = math.max(0.0, hy - borderWidth);
    final innerR = math.max(0.0, r - borderWidth);

    final fillPaint = Paint()
      ..color = fillColor
      ..isAntiAlias = false;
    final borderPaint = Paint()
      ..color = borderColor
      ..isAntiAlias = false;

    final cols = (size.width / cellSize).ceil();
    final rows = (size.height / cellSize).ceil();

    for (var row = 0; row < rows; row++) {
      final cy = (row + 0.5) * cellSize;
      final py = cy - hy;
      final top = row * cellSize;
      final cellH = math.min(cellSize, size.height - top);
      for (var col = 0; col < cols; col++) {
        final cx = (col + 0.5) * cellSize;
        final px = cx - hx;
        if (_sdRoundedBox(px, py, hx, hy, r) > 0) continue;
        final left = col * cellSize;
        final cellW = math.min<double>(cellSize, size.width - left);
        final rect = Rect.fromLTWH(left, top, cellW, cellH);
        final insideFill =
            _sdRoundedBox(px, py, innerHx, innerHy, innerR) <= 0;
        canvas.drawRect(rect, insideFill ? fillPaint : borderPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PixelatedRoundedPanelPainter old) =>
      old.radius != radius ||
      old.borderWidth != borderWidth ||
      old.cellSize != cellSize ||
      old.fillColor != fillColor ||
      old.borderColor != borderColor;
}
