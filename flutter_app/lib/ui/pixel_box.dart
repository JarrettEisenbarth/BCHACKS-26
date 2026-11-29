import 'package:flutter/widgets.dart';

import 'pixel_theme.dart';

/// A filled rect with staircase corners, built from whole art-pixel cells.
Path steppedRectPath(Rect r, int cornerSteps, double unit) {
  final path = Path();
  final c = cornerSteps * unit;
  if (cornerSteps <= 0 || r.width < 2 * c || r.height < 2 * c) {
    return path..addRect(r);
  }
  for (var i = 0; i < cornerSteps; i++) {
    final inset = (cornerSteps - i) * unit;
    path
      ..addRect(Rect.fromLTRB(r.left + inset, r.top + i * unit, r.right - inset,
          r.top + (i + 1) * unit))
      ..addRect(Rect.fromLTRB(r.left + inset, r.bottom - (i + 1) * unit,
          r.right - inset, r.bottom - i * unit));
  }
  return path..addRect(Rect.fromLTRB(r.left, r.top + c, r.right, r.bottom - c));
}

/// Pixel-art container: stepped corners, solid outline, hard drop shadow.
///
/// Space for the shadow is always reserved; when [pressed], the box shifts
/// into the shadow's spot (classic "button down" look) without relayout.
class PixelBox extends StatelessWidget {
  final Widget? child;
  final Color color;
  final Color borderColor;
  final Color shadowColor;

  /// Sizes below are in art pixels.
  final int border;
  final int cornerSteps;
  final int shadow;
  final EdgeInsets padding;
  final bool pressed;

  const PixelBox({
    super.key,
    this.child,
    this.color = PixelPalette.panel,
    this.borderColor = PixelPalette.outline,
    this.shadowColor = PixelPalette.shadow,
    this.border = 1,
    this.cornerSteps = 1,
    this.shadow = 2,
    this.padding = const EdgeInsets.all(4),
    this.pressed = false,
  });

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    final s = px(shadow);
    final pressShift = pressed ? s : 0.0;
    return CustomPaint(
      painter: _PixelBoxPainter(
        unit: px.unit,
        color: color,
        borderColor: borderColor,
        shadowColor: shadowColor,
        border: border,
        cornerSteps: cornerSteps,
        shadow: shadow,
        pressed: pressed,
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          pressShift + px(border + padding.left),
          pressShift + px(border + padding.top),
          s - pressShift + px(border + padding.right),
          s - pressShift + px(border + padding.bottom),
        ),
        child: child,
      ),
    );
  }
}

class _PixelBoxPainter extends CustomPainter {
  final double unit;
  final Color color;
  final Color borderColor;
  final Color shadowColor;
  final int border;
  final int cornerSteps;
  final int shadow;
  final bool pressed;

  const _PixelBoxPainter({
    required this.unit,
    required this.color,
    required this.borderColor,
    required this.shadowColor,
    required this.border,
    required this.cornerSteps,
    required this.shadow,
    required this.pressed,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = shadow * unit;
    final box = Rect.fromLTWH(0, 0, size.width - s, size.height - s);
    if (box.isEmpty) return;
    final paint = Paint()..isAntiAlias = false;

    if (shadow > 0 && !pressed) {
      canvas.drawPath(
        steppedRectPath(box.shift(Offset(s, s)), cornerSteps, unit),
        paint..color = shadowColor,
      );
    }
    final face = pressed ? box.shift(Offset(s, s)) : box;
    canvas.drawPath(
      steppedRectPath(face, cornerSteps, unit),
      paint..color = borderColor,
    );
    canvas.drawPath(
      steppedRectPath(face.deflate(border * unit), cornerSteps, unit),
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _PixelBoxPainter old) =>
      old.unit != unit ||
      old.color != color ||
      old.borderColor != borderColor ||
      old.shadowColor != shadowColor ||
      old.border != border ||
      old.cornerSteps != cornerSteps ||
      old.shadow != shadow ||
      old.pressed != pressed;
}

/// Reference button built on [PixelBox]: sinks into its shadow while held.
/// Placeholder until the team's own button art lands.
class PixelButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final Color color;

  const PixelButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.color = PixelPalette.panel,
  });

  @override
  State<PixelButton> createState() => _PixelButtonState();
}

class _PixelButtonState extends State<PixelButton> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _set(true) : null,
        onTapUp: enabled ? (_) => _set(false) : null,
        onTapCancel: () => _set(false),
        onTap: widget.onPressed,
        child: PixelBox(
          pressed: _down,
          color: enabled ? widget.color : PixelPalette.surface,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: DefaultTextStyle.merge(
            style: PixelText.label.copyWith(
              color: enabled ? null : PixelPalette.muted,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
