import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'pixel_motion.dart';
import 'pixel_theme.dart';

const int _grid = 11;

/// Burger → X sprite frames on an 11×11 grid, as lists of (x, y) cells.
/// Bars collapse to the middle, then fold into an X.
final List<List<(int, int)>> kBurgerFrames = List.unmodifiable([
  _bars([2, 5, 8]),
  _bars([3, 5, 7]),
  _bars([4, 5, 6]),
  _bars([5]),
  [..._line(1, 3, 9, 7), ..._line(1, 7, 9, 3)],
  [..._line(1, 1, 9, 9), ..._line(1, 9, 9, 1)],
]);

List<(int, int)> _bars(List<int> rows) => [
      for (final y in rows)
        for (var x = 1; x <= 9; x++) (x, y),
    ];

/// Bresenham line between grid cells.
List<(int, int)> _line(int x0, int y0, int x1, int y1) {
  final cells = <(int, int)>[];
  final dx = (x1 - x0).abs();
  final dy = -(y1 - y0).abs();
  final sx = x0 < x1 ? 1 : -1;
  final sy = y0 < y1 ? 1 : -1;
  var err = dx + dy;
  var x = x0;
  var y = y0;
  while (true) {
    cells.add((x, y));
    if (x == x1 && y == y1) break;
    final e2 = 2 * err;
    if (e2 >= dy) {
      err += dy;
      x += sx;
    }
    if (e2 <= dx) {
      err += dx;
      y += sy;
    }
  }
  return cells;
}

/// Frame index for animation [progress] (0 = burger, 1 = X).
int burgerFrameFor(double progress) =>
    (progress.clamp(0.0, 1.0) * (kBurgerFrames.length - 1)).round();

/// Animated burger/close button. Plays the sprite frames forward when [open]
/// becomes true and backward when false.
class PixelBurgerButton extends StatelessWidget {
  final bool open;
  final VoidCallback onPressed;
  final Color color;

  /// Art pixels per sprite cell (icon is 11 cells wide).
  final int cellSize;
  final Duration duration;

  const PixelBurgerButton({
    super.key,
    required this.open,
    required this.onPressed,
    this.color = PixelPalette.ink,
    this.cellSize = 2,
    this.duration = PixelMotion.duration,
  });

  @override
  Widget build(BuildContext context) {
    final cell = PixelScale.of(context)(cellSize);
    return Semantics(
      button: true,
      label: open ? 'Close menu' : 'Open menu',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: open ? 1 : 0),
          duration: PixelMotion.durationOf(context, duration),
          builder: (context, t, _) => CustomPaint(
            size: Size.square(math.max(48, cell * _grid)),
            painter: _BurgerPainter(
              frame: burgerFrameFor(t),
              cell: cell,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

class _BurgerPainter extends CustomPainter {
  final int frame;
  final double cell;
  final Color color;

  const _BurgerPainter({
    required this.frame,
    required this.cell,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(
      ((size.width - cell * _grid) / 2 / cell).floorToDouble() * cell,
      ((size.height - cell * _grid) / 2 / cell).floorToDouble() * cell,
    );
    final paint = Paint()
      ..color = color
      ..isAntiAlias = false;
    for (final (x, y) in kBurgerFrames[frame]) {
      canvas.drawRect(
        Rect.fromLTWH(origin.dx + x * cell, origin.dy + y * cell, cell, cell),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BurgerPainter old) =>
      old.frame != frame || old.cell != cell || old.color != color;
}
