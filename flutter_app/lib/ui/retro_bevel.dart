import 'package:flutter/widgets.dart';

import 'pixel_theme.dart';

/// Crisp Win95/Pictochat bevel box: black outline, face fill, top/left light
/// bevel, and bottom/right dark bevel. When [pressed] is true, the light and
/// dark bevels invert.
class RetroBevel extends StatelessWidget {
  final Widget? child;
  final double outlineWidth;
  final double lightWidth;
  final double darkWidth;
  final Color faceColor;
  final Color outlineColor;
  final Color lightColor;
  final Color darkColor;
  final bool pressed;
  final EdgeInsetsGeometry padding;

  const RetroBevel({
    super.key,
    this.child,
    this.outlineWidth = 2.6,
    this.lightWidth = 2.5,
    this.darkWidth = 2.5,
    this.faceColor = PictoPalette.face,
    this.outlineColor = PictoPalette.outline,
    this.lightColor = PictoPalette.bevelLight,
    this.darkColor = PictoPalette.bevelDark,
    this.pressed = false,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RetroBevelPainter(
        outlineWidth: outlineWidth,
        lightWidth: lightWidth,
        darkWidth: darkWidth,
        faceColor: faceColor,
        outlineColor: outlineColor,
        lightColor: pressed ? darkColor : lightColor,
        darkColor: pressed ? lightColor : darkColor,
      ),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }
}

class _RetroBevelPainter extends CustomPainter {
  final double outlineWidth;
  final double lightWidth;
  final double darkWidth;
  final Color faceColor;
  final Color outlineColor;
  final Color lightColor;
  final Color darkColor;

  const _RetroBevelPainter({
    required this.outlineWidth,
    required this.lightWidth,
    required this.darkWidth,
    required this.faceColor,
    required this.outlineColor,
    required this.lightColor,
    required this.darkColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()..isAntiAlias = false;

    // Outer black outline.
    if (outlineWidth > 0) {
      canvas.drawRect(Offset.zero & size, paint..color = outlineColor);
    }

    final inner = Rect.fromLTRB(
      outlineWidth,
      outlineWidth,
      (size.width - outlineWidth).clamp(outlineWidth, size.width),
      (size.height - outlineWidth).clamp(outlineWidth, size.height),
    );
    if (inner.isEmpty) return;

    // Face fill.
    canvas.drawRect(inner, paint..color = faceColor);

    // Top & left light bevel.
    if (lightWidth > 0) {
      paint.color = lightColor;
      canvas.drawRect(
        Rect.fromLTWH(inner.left, inner.top, inner.width, lightWidth),
        paint,
      );
      canvas.drawRect(
        Rect.fromLTWH(inner.left, inner.top, lightWidth, inner.height),
        paint,
      );
    }

    // Bottom & right dark bevel.
    if (darkWidth > 0) {
      paint.color = darkColor;
      canvas.drawRect(
        Rect.fromLTWH(
          inner.left,
          inner.bottom - darkWidth,
          inner.width,
          darkWidth,
        ),
        paint,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          inner.right - darkWidth,
          inner.top,
          darkWidth,
          inner.height,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RetroBevelPainter old) =>
      old.outlineWidth != outlineWidth ||
      old.lightWidth != lightWidth ||
      old.darkWidth != darkWidth ||
      old.faceColor != faceColor ||
      old.outlineColor != outlineColor ||
      old.lightColor != lightColor ||
      old.darkColor != darkColor;
}

/// Interactive button built on [RetroBevel]. Inverts its bevel while held or
/// when [selected] is true, and dims its child when [onPressed] is null.
class RetroButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final bool selected;
  final double outlineWidth;
  final double lightWidth;
  final double darkWidth;
  final Color faceColor;
  final Color lightColor;
  final Color darkColor;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  const RetroButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.onLongPress,
    this.selected = false,
    this.outlineWidth = 3.6,
    this.lightWidth = 2.0,
    this.darkWidth = 2.0,
    this.faceColor = PictoPalette.face,
    this.lightColor = PictoPalette.bevelLight,
    this.darkColor = PictoPalette.bevelDark,
    this.padding = EdgeInsets.zero,
    this.semanticLabel,
  });

  @override
  State<RetroButton> createState() => _RetroButtonState();
}

class _RetroButtonState extends State<RetroButton> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null || widget.onLongPress != null;
    final pressed = _down || widget.selected;
    Widget content = widget.child;
    if (!enabled) {
      content = Opacity(opacity: 0.4, child: content);
    }
    return Semantics(
      button: true,
      enabled: enabled,
      selected: widget.selected,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _set(true) : null,
        onTapUp: enabled ? (_) => _set(false) : null,
        onTapCancel: () => _set(false),
        onTap: widget.onPressed,
        onLongPress: widget.onLongPress,
        child: RetroBevel(
          outlineWidth: widget.outlineWidth,
          lightWidth: widget.lightWidth,
          darkWidth: widget.darkWidth,
          faceColor: widget.faceColor,
          lightColor: widget.lightColor,
          darkColor: widget.darkColor,
          pressed: pressed,
          padding: widget.padding,
          child: Center(
            child: Transform.translate(
              offset: pressed ? const Offset(1, 1) : Offset.zero,
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}
