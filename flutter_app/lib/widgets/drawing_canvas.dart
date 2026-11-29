import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../drawing_model.dart';
import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';

/// Faint "Draw here!" hint shown on a blank canvas until the first touch.
/// Pre-extracted from the white background at bitmap resolution (1 image px =
/// 1 canvas px) so it lines up with the drawing grid.
const String kDrawHereGuideAsset = 'assets/draw_here_guide.png';
const int kDrawHereGuideWidth = 256;
const int kDrawHereGuideHeight = 257;

/// Sketch paper color (bitmap palette index 0).
const Color kPaperColor = Color(0xFFFAFBFD);

/// Ink swatches, matching the Pictochat Figma palette (14 inks).
const List<Color> kSketchInkPalette = [
  Color(0xFF000000), // Black
  Color(0xFF696969), // Gray
  Color(0xFFFF3333), // Red
  Color(0xFFF58941), // Orange
  Color(0xFFF8D64F), // Yellow
  Color(0xFFA3FA70), // Lime
  Color(0xFF2B9A50), // Green
  Color(0xFF2AECF3), // Cyan
  Color(0xFF227FEA), // Blue
  Color(0xFF846AF7), // Indigo
  Color(0xFFAE38F8), // Violet
  Color(0xFFF482C8), // Pink
  Color(0xFF994623), // Brown
  Color(0xFFFFFFFF), // White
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
  final bool isClear;

  _Stroke(this.index, this.diameter, this.points) : isClear = false;
  _Stroke.clear()
      : index = 0,
        diameter = 0,
        points = const [],
        isClear = true;
}

/// Holds bitmap drawing state for [DrawingCanvas].
///
/// Strokes are kept locally so undo/redo can replay them over [_base] (blank,
/// or a loaded payload); only the flattened bitmap is ever sent.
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
  final List<_Stroke> _redo = [];
  _Stroke? _active;
  int _selectedIndex = 1;
  int _lastInkIndex = 1;
  bool _eyedropper = false;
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
  bool get canRedo => _redo.isNotEmpty;
  bool get isEraser => _selectedIndex == 0;
  bool get isEyedropper => _eyedropper;
  int get selectedInkIndex => _selectedIndex;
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
    if (i < 0) return;
    final nextIndex = i + 1;
    if (_selectedIndex == nextIndex && !_eyedropper) return;
    _selectedIndex = nextIndex;
    _lastInkIndex = nextIndex;
    _eyedropper = false;
    _bumpAndNotify();
  }

  void selectPen() {
    if (_selectedIndex != 0 && !_eyedropper) return;
    _selectedIndex = _lastInkIndex;
    _eyedropper = false;
    _bumpAndNotify();
  }

  void selectEraser() {
    if (_selectedIndex == 0 && !_eyedropper) return;
    _selectedIndex = 0;
    _eyedropper = false;
    _bumpAndNotify();
  }

  void setEyedropper(bool on) {
    if (_eyedropper == on) return;
    _eyedropper = on;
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
    _Stroke rotateStroke(_Stroke s) => s.isClear
        ? s
        : _Stroke(s.index, s.diameter, s.points.map(rotatePoint).toList());
    for (var i = 0; i < _strokes.length; i++) {
      _strokes[i] = rotateStroke(_strokes[i]);
    }
    for (var i = 0; i < _redo.length; i++) {
      _redo[i] = rotateStroke(_redo[i]);
    }
    final active = _active;
    if (active != null) {
      _active = rotateStroke(active);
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
    if (_eyedropper) {
      final px = p.dx.floor().clamp(0, _width - 1);
      final py = p.dy.floor().clamp(0, _height - 1);
      final sampled = _pixels[py * _width + px];
      _eyedropper = false;
      if (sampled == 0) {
        _selectedIndex = 0;
      } else {
        _selectedIndex = sampled;
        _lastInkIndex = sampled;
      }
      _bumpAndNotify();
      return;
    }
    _redo.clear();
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
    _redo.add(_strokes.removeLast());
    _rebuild();
  }

  void redo() {
    if (_redo.isEmpty) return;
    _strokes.add(_redo.removeLast());
    _rebuild();
  }

  /// Clears the canvas as an undoable step (so Undo restores the sketch).
  void clearUndoable() {
    if (!hasContent && _active == null) return;
    _active = null;
    _redo.clear();
    _strokes.add(_Stroke.clear());
    _rebuild();
  }

  void clear() {
    _active = null;
    _strokes.clear();
    _redo.clear();
    _base = Uint8List(_width * _height);
    _rebuild();
  }

  /// Replaces the canvas with [payload] (e.g. to edit the active main
  /// broadcast). Colors are mapped to the nearest local palette entry; other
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
    _redo.clear();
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
      if (s.isClear) {
        pixels.fillRange(0, pixels.length, 0);
        continue;
      }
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

  /// Show the [kDrawHereGuideAsset] hint (25% opacity, centered) on a blank
  /// canvas; it disappears for good as soon as someone touches the canvas.
  final bool showDrawHereGuide;

  const DrawingCanvas({
    super.key,
    required this.controller,
    this.adaptiveOrientation = false,
    this.showToolbar = true,
    this.fullBleed = false,
    this.showDrawHereGuide = false,
  });

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  int? _activePointerId;
  bool _guideDismissed = false;

  bool get _guideVisible =>
      widget.showDrawHereGuide &&
      !_guideDismissed &&
      !widget.controller.hasContent;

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
        Widget buildSurface() => LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, constraints.maxHeight);
                return Listener(
                  key: const Key('sketch_canvas_surface'),
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    if (_activePointerId != null) return;
                    _activePointerId = event.pointer;
                    _guideDismissed = true;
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
                        if (_guideVisible)
                          IgnorePointer(
                            child: Center(
                              child: SizedBox(
                                // Canvas px -> screen px, same as the bitmap.
                                width: kDrawHereGuideWidth *
                                    size.width /
                                    controller.width,
                                height: kDrawHereGuideHeight *
                                    size.height /
                                    controller.height,
                                child: Opacity(
                                  key: const Key('draw_here_guide'),
                                  opacity: 0.25,
                                  child: Image.asset(
                                    kDrawHereGuideAsset,
                                    fit: BoxFit.fill,
                                    filterQuality: FilterQuality.none,
                                    isAntiAlias: false,
                                    excludeFromSemantics: true,
                                  ),
                                ),
                              ),
                            ),
                          )
                      ],
                    ),
                  ),
                );
              },
            );

        final sheet = AspectRatio(
          aspectRatio: controller.width / controller.height,
          child: widget.fullBleed
              ? ColoredBox(
                  color: kPaperColor,
                  child: ClipRect(child: buildSurface()),
                )
              : PixelBox(
                  color: kPaperColor,
                  cornerSteps: 0,
                  shadow: 2,
                  padding: EdgeInsets.zero,
                  child: ClipRect(child: buildSurface()),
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
              const SizedBox(height: 8),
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
    final px = PixelScale.of(context);
    return PixelBox(
      shadow: 2,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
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
                      onTap: () => controller.selectColor(kSketchInkPalette[i]),
                    ),
                    SizedBox(width: px(2)),
                  ],
                  PixelButton(
                    key: const Key('canvas_eraser_button'),
                    color: controller.isEraser
                        ? PixelPalette.surface
                        : PixelPalette.panel,
                    onPressed: controller.selectEraser,
                    child: const Text('ERASE'),
                  ),
                  SizedBox(width: px(3)),
                  for (final brush in kBrushSizes) ...[
                    _BrushSizeButton(
                      key: Key('brush_${brush.label.toLowerCase()}'),
                      diameter: brush.diameter,
                      selected: controller.selectedDiameter == brush.diameter,
                      activeColor: controller.isEraser
                          ? PixelPalette.muted
                          : controller.selectedColor,
                      onTap: () => controller.selectDiameter(brush.diameter),
                    ),
                    SizedBox(width: px(2)),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(width: px(2)),
          PixelButton(
            key: const Key('canvas_undo_button'),
            onPressed: controller.canUndo ? controller.undo : null,
            child: const Text('UNDO'),
          ),
          SizedBox(width: px(2)),
          PixelButton(
            key: const Key('canvas_clear_button'),
            onPressed: controller.hasContent || controller.canUndo
                ? controller.clear
                : null,
            child: const Text('CLR'),
          ),
        ],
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
    final px = PixelScale.of(context);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: PixelBox(
        pressed: selected,
        color: color,
        borderColor: selected ? PixelPalette.accent : PixelPalette.outline,
        border: selected ? 2 : 1,
        padding: EdgeInsets.zero,
        child: SizedBox.square(dimension: px(14)),
      ),
    );
  }
}

class _BrushSizeButton extends StatelessWidget {
  final double diameter;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  const _BrushSizeButton({
    super.key,
    required this.diameter,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: PixelBox(
        pressed: selected,
        color: selected ? PixelPalette.surface : PixelPalette.panel,
        padding: const EdgeInsets.all(2),
        child: SizedBox.square(
          dimension: px(12),
          child: Center(
            child: SizedBox.square(
              dimension: px(diameter),
              child: ColoredBox(color: activeColor),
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
