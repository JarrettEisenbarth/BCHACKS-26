import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../drawing_model.dart';

/// Sketch paper color (bitmap palette index 0).
const Color kPaperColor = Color(0xFFFAFBFD);

/// Ink swatches, tuned for high contrast on [kPaperColor].
const List<Color> kSketchInkPalette = [
  Color(0xFF0F172A), // Charcoal
  Color(0xFF1D4ED8), // Cobalt
  Color(0xFFE11D48), // Crimson
  Color(0xFF059669), // Emerald
  Color(0xFFD97706), // Amber
  Color(0xFF7C3AED), // Violet
  Color(0xFF0EA5E9), // Sky
  Color(0xFFDB2777), // Pink
  Color(0xFF65A30D), // Lime
  Color(0xFF78350F), // Brown
];

/// Bitmap palette: `[paper, ...inks]`. Ink `i` is bitmap index `i + 1`.
final List<int> kBitmapPalette = List.unmodifiable([
  kPaperColor.toARGB32(),
  for (final c in kSketchInkPalette) c.toARGB32(),
]);

/// Brush diameters in bitmap pixels.
const List<({String label, double diameter, double previewRadius})>
    kBrushSizes = [
  (label: 'Fine', diameter: 3.0, previewRadius: 3.0),
  (label: 'Medium', diameter: 6.0, previewRadius: 5.5),
  (label: 'Bold', diameter: 12.0, previewRadius: 8.5),
];

class _Stroke {
  final int index;
  final double diameter;
  final List<Offset> points;

  _Stroke(this.index, this.diameter, this.points);
}

/// Holds bitmap drawing state for [DrawingCanvas].
///
/// Strokes are kept locally so undo can replay them over [_base] (blank, or a
/// loaded payload); only the flattened bitmap is ever sent.
///
/// The bitmap is portrait ([kBitmapWidth]×[kBitmapHeight]) by default and can
/// switch to landscape via [setLandscape], which rotates existing content 90°
/// so it stays put relative to the physical screen.
class DrawingCanvasController extends ChangeNotifier {
  int _width = kBitmapWidth;
  int _height = kBitmapHeight;
  Uint8List _base = Uint8List(kBitmapWidth * kBitmapHeight);
  Uint8List _pixels = Uint8List(kBitmapWidth * kBitmapHeight);
  final List<_Stroke> _strokes = [];
  _Stroke? _active;
  int _selectedIndex = 1;
  double _selectedDiameter = kBrushSizes[1].diameter;
  int _revision = 0;
  int _contentRevision = -1;
  bool _hasContent = false;

  int get width => _width;
  int get height => _height;
  bool get isLandscape => _width > _height;
  Uint8List get pixels => _pixels;
  int get revision => _revision;
  int get strokeCount => _strokes.length;
  bool get canUndo => _strokes.isNotEmpty || _active != null;
  bool get isEraser => _selectedIndex == 0;
  double get selectedDiameter => _selectedDiameter;
  Color get selectedColor => Color(kBitmapPalette[_selectedIndex]);

  /// Whether any non-paper pixel exists.
  bool get hasContent {
    if (_contentRevision != _revision) {
      _hasContent = _pixels.any((p) => p != 0);
      _contentRevision = _revision;
    }
    return _hasContent;
  }

  void selectColor(Color color) {
    final i = kSketchInkPalette.indexWhere(
      (c) => c.toARGB32() == color.toARGB32(),
    );
    if (i < 0 || _selectedIndex == i + 1) return;
    _selectedIndex = i + 1;
    _bumpAndNotify();
  }

  void selectEraser() {
    if (_selectedIndex == 0) return;
    _selectedIndex = 0;
    _bumpAndNotify();
  }

  void selectDiameter(double diameter) {
    if (_selectedDiameter == diameter) return;
    _selectedDiameter = diameter;
    _bumpAndNotify();
  }

  /// Switches between portrait and landscape bitmaps, rotating the drawing,
  /// its undo history, and any in-progress stroke.
  ///
  /// Portrait → landscape turns content 90° counter-clockwise (content stays
  /// glued to the glass when the device is turned counter-clockwise, Android's
  /// usual "landscape"); landscape → portrait is the exact inverse, so
  /// round-trips are lossless.
  void setLandscape(bool landscape) {
    if (landscape == isLandscape) return;
    final ccw = landscape;
    final w = _width;
    final h = _height;
    Offset rotatePoint(Offset p) =>
        ccw ? Offset(p.dy, w - p.dx) : Offset(h - p.dy, p.dx);

    _base = _rotatePixels(_base, w, h, ccw);
    for (var i = 0; i < _strokes.length; i++) {
      final s = _strokes[i];
      _strokes[i] =
          _Stroke(s.index, s.diameter, s.points.map(rotatePoint).toList());
    }
    final active = _active;
    if (active != null) {
      _active = _Stroke(active.index, active.diameter,
          active.points.map(rotatePoint).toList());
    }
    _width = h;
    _height = w;
    _rebuild();
  }

  static Uint8List _rotatePixels(Uint8List src, int w, int h, bool ccw) {
    final out = Uint8List(src.length);
    for (var y = 0; y < h; y++) {
      final row = y * w;
      for (var x = 0; x < w; x++) {
        final v = src[row + x];
        if (v == 0) continue;
        // New image is h wide, w tall.
        if (ccw) {
          out[(w - 1 - x) * h + y] = v;
        } else {
          out[x * h + (h - 1 - y)] = v;
        }
      }
    }
    return out;
  }

  void startStroke(Offset localPosition, Size canvasSize) {
    if (canvasSize.width <= 0 || canvasSize.height <= 0) return;
    final p = _toBitmap(localPosition, canvasSize);
    _active = _Stroke(_selectedIndex, _selectedDiameter, [p]);
    _stamp(_pixels, p, p, _selectedDiameter, _selectedIndex);
    _bumpAndNotify();
  }

  void appendPoint(Offset localPosition, Size canvasSize) {
    final active = _active;
    if (active == null || canvasSize.width <= 0 || canvasSize.height <= 0) {
      return;
    }
    final next = _toBitmap(localPosition, canvasSize);
    final prev = active.points.last;
    // Skip sub-pixel jitter.
    if ((next - prev).distanceSquared < 0.25) return;
    active.points.add(next);
    _stamp(_pixels, prev, next, active.diameter, active.index);
    _bumpAndNotify();
  }

  void endStroke() {
    final active = _active;
    _active = null;
    if (active != null) {
      _strokes.add(active);
      _bumpAndNotify();
    }
  }

  void cancelActiveStroke() {
    if (_active == null) return;
    _active = null;
    _rebuild();
  }

  void undo() {
    if (_active != null) {
      cancelActiveStroke();
      return;
    }
    if (_strokes.isEmpty) return;
    _strokes.removeLast();
    _rebuild();
  }

  void clear() {
    _active = null;
    _strokes.clear();
    _base = Uint8List(_width * _height);
    _rebuild();
  }

  /// Replaces the canvas with [payload] (e.g. to edit the active main
  /// unicast). Colors are mapped to the nearest local palette entry; other
  /// sizes are nearest-neighbor resampled. Undo cannot go past the load.
  void loadPayload(DrawingPayload payload) {
    final remap = [
      for (final argb in payload.palette) _nearestPaletteIndex(argb),
    ];
    final base = Uint8List(_width * _height);
    for (var y = 0; y < _height; y++) {
      final sy = y * payload.height ~/ _height;
      for (var x = 0; x < _width; x++) {
        final sx = x * payload.width ~/ _width;
        base[y * _width + x] = remap[payload.pixels[sy * payload.width + sx]];
      }
    }
    _active = null;
    _strokes.clear();
    _base = base;
    _rebuild();
  }

  DrawingPayload toPayload() => DrawingPayload(
        width: _width,
        height: _height,
        palette: kBitmapPalette,
        pixels: Uint8List.fromList(_pixels),
      );

  void _rebuild() {
    final pixels = Uint8List.fromList(_base);
    final strokes = [..._strokes, if (_active != null) _active!];
    for (final s in strokes) {
      for (var i = 0; i < s.points.length; i++) {
        final from = s.points[i == 0 ? 0 : i - 1];
        _stamp(pixels, from, s.points[i], s.diameter, s.index);
      }
    }
    _pixels = pixels;
    _bumpAndNotify();
  }

  void _bumpAndNotify() {
    _revision++;
    notifyListeners();
  }

  void _stamp(
    Uint8List pixels,
    Offset from,
    Offset to,
    double diameter,
    int index,
  ) =>
      stampSegment(
        pixels,
        _width,
        _height,
        x0: from.dx,
        y0: from.dy,
        x1: to.dx,
        y1: to.dy,
        diameter: diameter,
        index: index,
      );

  Offset _toBitmap(Offset local, Size size) => Offset(
        (local.dx / size.width * _width).clamp(0.0, _width - 0.001),
        (local.dy / size.height * _height).clamp(0.0, _height - 0.001),
      );

  static int _nearestPaletteIndex(int argb) {
    var best = 0;
    var bestDist = 1 << 30;
    for (var i = 0; i < kBitmapPalette.length; i++) {
      final c = kBitmapPalette[i];
      final dr = ((c >> 16) & 0xFF) - ((argb >> 16) & 0xFF);
      final dg = ((c >> 8) & 0xFF) - ((argb >> 8) & 0xFF);
      final db = (c & 0xFF) - (argb & 0xFF);
      final d = dr * dr + dg * dg + db * db;
      if (d < bestDist) {
        bestDist = d;
        best = i;
      }
    }
    return best;
  }
}

/// Mobile-first touch drawing pad: palette-indexed bitmap with single-pointer
/// tracking, ink swatches, eraser, brush sizes, undo, and clear.
class DrawingCanvas extends StatefulWidget {
  final DrawingCanvasController controller;

  /// Switch the bitmap to landscape when the available area is wider than
  /// tall (rotating any drawing with it), so the canvas always fills the
  /// largest fit. Off by default: the Draw tab stays portrait.
  final bool adaptiveOrientation;

  /// Show the built-in tool strip under the canvas.
  final bool showToolbar;

  /// Edge-to-edge sheet with no rounded frame (for full-screen layouts).
  final bool fullBleed;

  const DrawingCanvas({
    super.key,
    required this.controller,
    this.adaptiveOrientation = false,
    this.showToolbar = true,
    this.fullBleed = false,
  });

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  int? _activePointerId;

  void _syncOrientation(BoxConstraints area) {
    if (!widget.adaptiveOrientation ||
        !area.hasBoundedWidth ||
        !area.hasBoundedHeight) {
      return;
    }
    final landscape = area.maxWidth > area.maxHeight;
    if (landscape == widget.controller.isLandscape) return;
    // Can't notify listeners mid-build; flip right after this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Commit any stroke in progress; the finger's mapping is about to change.
      if (_activePointerId != null) {
        _activePointerId = null;
        widget.controller.endStroke();
      }
      widget.controller.setLandscape(landscape);
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final sheet = AspectRatio(
          aspectRatio: controller.width / controller.height,
          child: Container(
            decoration: widget.fullBleed
                ? const BoxDecoration(color: kPaperColor)
                : BoxDecoration(
                    color: kPaperColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFCBD5E1),
                      width: 1.5,
                    ),
                  ),
            clipBehavior: widget.fullBleed ? Clip.hardEdge : Clip.antiAlias,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, constraints.maxHeight);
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
                          painter: BitmapPainter(
                            pixels: controller.pixels,
                            width: controller.width,
                            height: controller.height,
                            palette: kBitmapPalette,
                            revision: controller.revision,
                          ),
                        ),
                        if (!controller.hasContent)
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
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, area) {
                  _syncOrientation(area);
                  return Center(child: sheet);
                },
              ),
            ),
            if (widget.showToolbar) ...[
              const SizedBox(height: 10),
              _ToolbarStrip(controller: controller),
            ],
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
    Widget divider(double hMargin) => Container(
          width: 1,
          height: 22,
          margin: EdgeInsets.symmetric(horizontal: hMargin),
          color: const Color(0xFFE2E8F0),
        );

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
                        selected: !controller.isEraser &&
                            controller.selectedColor.toARGB32() ==
                                kSketchInkPalette[i].toARGB32(),
                        onTap: () =>
                            controller.selectColor(kSketchInkPalette[i]),
                      ),
                      const SizedBox(width: 5),
                    ],
                    IconButton(
                      key: const Key('canvas_eraser_button'),
                      tooltip: 'Eraser',
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                      padding: EdgeInsets.zero,
                      isSelected: controller.isEraser,
                      style: IconButton.styleFrom(
                        backgroundColor: controller.isEraser
                            ? const Color(0xFF1D4ED8).withValues(alpha: 0.10)
                            : Colors.transparent,
                      ),
                      onPressed: controller.selectEraser,
                      icon:
                          const Icon(Icons.auto_fix_normal_outlined, size: 20),
                    ),
                    divider(6),
                    for (final brush in kBrushSizes) ...[
                      _BrushSizeButton(
                        key: Key('brush_${brush.label.toLowerCase()}'),
                        label: brush.label,
                        previewRadius: brush.previewRadius,
                        selected: controller.selectedDiameter == brush.diameter,
                        activeColor: controller.isEraser
                            ? const Color(0xFF94A3B8)
                            : controller.selectedColor,
                        onTap: () => controller.selectDiameter(brush.diameter),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ],
                ),
              ),
            ),
            divider(4),
            IconButton(
              key: const Key('canvas_undo_button'),
              tooltip: 'Undo stroke',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              padding: EdgeInsets.zero,
              onPressed: controller.canUndo ? controller.undo : null,
              icon: const Icon(Icons.undo_rounded, size: 20),
            ),
            IconButton(
              key: const Key('canvas_clear_button'),
              tooltip: 'Clear canvas',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              padding: EdgeInsets.zero,
              onPressed: controller.hasContent || controller.canUndo
                  ? controller.clear
                  : null,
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

/// Paints a palette-indexed bitmap scaled into [targetRect] (or the whole
/// canvas) with crisp, non-antialiased pixels. Shared by [DrawingCanvas] and
/// read-only previews.
class BitmapPainter extends CustomPainter {
  final Uint8List pixels;
  final int width;
  final int height;
  final List<int> palette;
  final int revision;
  final Rect? targetRect;
  final bool paintPaper;

  const BitmapPainter({
    required this.pixels,
    required this.width,
    required this.height,
    required this.palette,
    this.revision = 0,
    this.targetRect,
    this.paintPaper = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = targetRect ?? Offset.zero & size;
    if (rect.width <= 0 || rect.height <= 0) return;

    canvas.save();
    canvas.translate(rect.left, rect.top);
    canvas.scale(rect.width / width, rect.height / height);

    if (paintPaper) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Paint()..color = Color(palette[0]),
      );
    }

    // One path per palette color, built from horizontal pixel runs.
    final paths = <int, Path>{};
    for (var y = 0; y < height; y++) {
      final row = y * width;
      var x = 0;
      while (x < width) {
        final idx = pixels[row + x];
        final start = x;
        while (x < width && pixels[row + x] == idx) {
          x++;
        }
        if (idx != 0) {
          paths.putIfAbsent(idx, Path.new).addRect(
                Rect.fromLTRB(
                  start.toDouble(),
                  y.toDouble(),
                  x.toDouble(),
                  y + 1.0,
                ),
              );
        }
      }
    }
    final paint = Paint()..isAntiAlias = false;
    for (final entry in paths.entries) {
      paint.color = Color(palette[math.min(entry.key, palette.length - 1)]);
      canvas.drawPath(entry.value, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant BitmapPainter oldDelegate) =>
      oldDelegate.revision != revision ||
      !identical(oldDelegate.pixels, pixels) ||
      oldDelegate.targetRect != targetRect ||
      oldDelegate.paintPaper != paintPaper;
}
