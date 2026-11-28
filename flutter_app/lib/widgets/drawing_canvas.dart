import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../drawing_model.dart';

/// Shared ink palette tuned for high contrast on `#FAFBFD` sketch paper.
const List<Color> kSketchInkPalette = [
  Color(0xFF0F172A), // Charcoal ink
  Color(0xFF1D4ED8), // Cobalt signal
  Color(0xFFE11D48), // Crimson
  Color(0xFF059669), // Emerald
  Color(0xFFD97706), // Amber
  Color(0xFF7C3AED), // Violet
];

/// Normalized brush widths (relative to canvas shortest side).
const List<({String label, double normalizedWidth, double previewRadius})>
    kBrushSizes = [
  (label: 'Fine', normalizedWidth: 0.008, previewRadius: 3.0),
  (label: 'Medium', normalizedWidth: 0.016, previewRadius: 5.5),
  (label: 'Bold', normalizedWidth: 0.030, previewRadius: 8.5),
];

/// Holds active drawing state for [DrawingCanvas].
class DrawingCanvasController extends ChangeNotifier {
  final List<DrawingStroke> _strokes = [];
  List<DrawingPoint>? _activePoints;
  Color _selectedColor = kSketchInkPalette.first;
  double _selectedNormalizedWidth = kBrushSizes[1].normalizedWidth;
  double _aspectRatio = 1.0;
  int _revision = 0;

  List<DrawingStroke> get strokes => List.unmodifiable(_strokes);
  Color get selectedColor => _selectedColor;
  double get selectedNormalizedWidth => _selectedNormalizedWidth;
  double get aspectRatio => _aspectRatio;
  int get revision => _revision;
  bool get hasStrokes =>
      _strokes.isNotEmpty || (_activePoints != null && _activePoints!.isNotEmpty);

  List<DrawingStroke> get renderableStrokes {
    final active = _activePoints;
    if (active == null || active.isEmpty) {
      return List.unmodifiable(_strokes);
    }
    return List.unmodifiable([
      ..._strokes,
      DrawingStroke(
        colorValue: _selectedColor.toARGB32(),
        strokeWidth: _selectedNormalizedWidth,
        points: List.unmodifiable(active),
      ),
    ]);
  }

  void updateAspectRatio(double ratio) {
    if (ratio <= 0 || ratio.isNaN || ratio.isInfinite) return;
    _aspectRatio = ratio;
  }

  void selectColor(Color color) {
    if (_selectedColor.toARGB32() == color.toARGB32()) return;
    _selectedColor = color;
    _bumpAndNotify();
  }

  void selectNormalizedWidth(double width) {
    if (_selectedNormalizedWidth == width) return;
    _selectedNormalizedWidth = width;
    _bumpAndNotify();
  }

  void startStroke(Offset localPosition, Size canvasSize) {
    if (canvasSize.width <= 0 || canvasSize.height <= 0) return;
    updateAspectRatio(canvasSize.width / canvasSize.height);
    _activePoints = [_normalize(localPosition, canvasSize)];
    _bumpAndNotify();
  }

  void appendPoint(Offset localPosition, Size canvasSize) {
    final active = _activePoints;
    if (active == null || canvasSize.width <= 0 || canvasSize.height <= 0) {
      return;
    }
    final next = _normalize(localPosition, canvasSize);
    if (active.isNotEmpty) {
      final prev = active.last;
      final dx = next.x - prev.x;
      final dy = next.y - prev.y;
      // Skip sub-pixel jitter while keeping smooth curves.
      if ((dx * dx + dy * dy) < 0.000004) return;
    }
    active.add(next);
    _bumpAndNotify();
  }

  void endStroke() {
    final active = _activePoints;
    _activePoints = null;
    if (active != null && active.isNotEmpty) {
      _strokes.add(
        DrawingStroke(
          colorValue: _selectedColor.toARGB32(),
          strokeWidth: _selectedNormalizedWidth,
          points: List.unmodifiable(active),
        ),
      );
      _bumpAndNotify();
    }
  }

  void cancelActiveStroke() {
    if (_activePoints == null) return;
    _activePoints = null;
    _bumpAndNotify();
  }

  void undo() {
    if (_activePoints != null) {
      _activePoints = null;
      _bumpAndNotify();
      return;
    }
    if (_strokes.isEmpty) return;
    _strokes.removeLast();
    _bumpAndNotify();
  }

  void clear() {
    if (_strokes.isEmpty && _activePoints == null) return;
    _activePoints = null;
    _strokes.clear();
    _bumpAndNotify();
  }

  /// Replaces the canvas contents with [payload] so the user can edit their
  /// active main unicast introduction.
  void loadPayload(DrawingPayload payload) {
    _activePoints = null;
    _strokes
      ..clear()
      ..addAll(payload.strokes);
    _aspectRatio = payload.aspectRatio;
    _bumpAndNotify();
  }

  DrawingPayload toPayload() => DrawingPayload(
        aspectRatio: _aspectRatio,
        strokes: List.unmodifiable(_strokes),
      );

  void _bumpAndNotify() {
    _revision++;
    notifyListeners();
  }

  static DrawingPoint _normalize(Offset offset, Size size) => DrawingPoint(
        (offset.dx / size.width).clamp(0.0, 1.0),
        (offset.dy / size.height).clamp(0.0, 1.0),
      );
}

/// Mobile-first touch drawing pad with zero-slop single-pointer tracking,
/// ink swatches, brush nibs, undo, and clear.
class DrawingCanvas extends StatefulWidget {
  final DrawingCanvasController controller;

  const DrawingCanvas({
    super.key,
    required this.controller,
  });

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  int? _activePointerId;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFFAFBFD),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                ),
                clipBehavior: Clip.antiAlias,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final size = Size(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    );
                    controller.updateAspectRatio(
                      size.height > 0 ? size.width / size.height : 1.0,
                    );
                    return Listener(
                      key: const Key('sketch_canvas_surface'),
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (event) {
                        if (_activePointerId != null) return;
                        _activePointerId = event.pointer;
                        controller.startStroke(event.localPosition, size);
                      },
                      onPointerMove: (event) {
                        if (event.pointer != _activePointerId) return;
                        controller.appendPoint(event.localPosition, size);
                      },
                      onPointerUp: (event) {
                        if (event.pointer != _activePointerId) return;
                        _activePointerId = null;
                        controller.endStroke();
                      },
                      onPointerCancel: (event) {
                        if (event.pointer != _activePointerId) return;
                        _activePointerId = null;
                        controller.cancelActiveStroke();
                      },
                      child: RepaintBoundary(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CustomPaint(
                              painter: SketchStrokePainter(
                                strokes: controller.renderableStrokes,
                                revision: controller.revision,
                                showDotGrid: true,
                              ),
                            ),
                            if (!controller.hasStrokes)
                              IgnorePointer(
                                child: Center(
                                  child: Text(
                                    'Draw with your finger',
                                    style: TextStyle(
                                      color: const Color(0xFF64748B)
                                          .withValues(alpha: 0.75),
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                      letterSpacing: 0.1,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 10),
            _ToolbarStrip(controller: controller),
          ],
        );
      },
    );
  }
}

class _ToolbarStrip extends StatelessWidget {
  final DrawingCanvasController controller;

  const _ToolbarStrip({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < kSketchInkPalette.length; i++) ...[
                      _ColorSwatchButton(
                        key: Key('ink_swatch_$i'),
                        color: kSketchInkPalette[i],
                        selected: controller.selectedColor.toARGB32() ==
                            kSketchInkPalette[i].toARGB32(),
                        onTap: () =>
                            controller.selectColor(kSketchInkPalette[i]),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Container(
                      width: 1,
                      height: 22,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      color: const Color(0xFFE2E8F0),
                    ),
                    for (final brush in kBrushSizes) ...[
                      _BrushSizeButton(
                        key: Key('brush_${brush.label.toLowerCase()}'),
                        label: brush.label,
                        previewRadius: brush.previewRadius,
                        selected: controller.selectedNormalizedWidth ==
                            brush.normalizedWidth,
                        activeColor: controller.selectedColor,
                        onTap: () => controller.selectNormalizedWidth(
                          brush.normalizedWidth,
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ],
                ),
              ),
            ),
            Container(
              width: 1,
              height: 22,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: const Color(0xFFE2E8F0),
            ),
            IconButton(
              key: const Key('canvas_undo_button'),
              tooltip: 'Undo stroke',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              padding: EdgeInsets.zero,
              onPressed: controller.hasStrokes ? controller.undo : null,
              icon: const Icon(Icons.undo_rounded, size: 20),
            ),
            IconButton(
              key: const Key('canvas_clear_button'),
              tooltip: 'Clear canvas',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              padding: EdgeInsets.zero,
              onPressed: controller.hasStrokes ? controller.clear : null,
              icon: const Icon(Icons.delete_sweep_outlined, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorSwatchButton extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _ColorSwatchButton({
    super.key,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: 32,
        height: 32,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? const Color(0xFF1D4ED8) : Colors.transparent,
            width: 2,
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

class _BrushSizeButton extends StatelessWidget {
  final String label;
  final double previewRadius;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  const _BrushSizeButton({
    super.key,
    required this.label,
    required this.previewRadius,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '$label brush',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFF1D4ED8).withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Container(
            width: previewRadius * 2,
            height: previewRadius * 2,
            decoration: BoxDecoration(
              color: activeColor,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared custom painter used by both [DrawingCanvas] and read-only previews.
class SketchStrokePainter extends CustomPainter {
  final List<DrawingStroke> strokes;
  final int revision;
  final bool showDotGrid;
  final Rect? targetRect;

  const SketchStrokePainter({
    required this.strokes,
    this.revision = 0,
    this.showDotGrid = false,
    this.targetRect,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = targetRect ?? Offset.zero & size;
    if (rect.width <= 0 || rect.height <= 0) return;

    if (showDotGrid) {
      final dotPaint = Paint()
        ..color = const Color(0xFFCBD5E1).withValues(alpha: 0.65)
        ..style = PaintingStyle.fill;
      const spacing = 22.0;
      for (double y = rect.top + spacing; y < rect.bottom; y += spacing) {
        for (double x = rect.left + spacing; x < rect.right; x += spacing) {
          canvas.drawCircle(Offset(x, y), 1.1, dotPaint);
        }
      }
    }

    final shortestSide = math.min(rect.width, rect.height);

    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      final pixelWidth = math.max(1.5, stroke.strokeWidth * shortestSide);
      final paint = Paint()
        ..color = Color(stroke.colorValue)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = pixelWidth;

      if (stroke.points.length == 1) {
        final pt = _project(stroke.points.first, rect);
        paint.style = PaintingStyle.fill;
        canvas.drawCircle(pt, pixelWidth / 2, paint);
        continue;
      }

      paint.style = PaintingStyle.stroke;
      final path = Path();
      final first = _project(stroke.points.first, rect);
      path.moveTo(first.dx, first.dy);

      for (var i = 1; i < stroke.points.length - 1; i++) {
        final current = _project(stroke.points[i], rect);
        final next = _project(stroke.points[i + 1], rect);
        final mid = Offset(
          (current.dx + next.dx) / 2,
          (current.dy + next.dy) / 2,
        );
        path.quadraticBezierTo(current.dx, current.dy, mid.dx, mid.dy);
      }

      final last = _project(stroke.points.last, rect);
      path.lineTo(last.dx, last.dy);
      canvas.drawPath(path, paint);
    }
  }

  static Offset _project(DrawingPoint pt, Rect rect) => Offset(
        rect.left + pt.x * rect.width,
        rect.top + pt.y * rect.height,
      );

  @override
  bool shouldRepaint(covariant SketchStrokePainter oldDelegate) =>
      oldDelegate.revision != revision ||
      oldDelegate.strokes != strokes ||
      oldDelegate.showDotGrid != showDotGrid ||
      oldDelegate.targetRect != targetRect;
}
