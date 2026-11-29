import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../drawing_model.dart';
import '../pixel_font.dart';
import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';
import 'canvas_text_dialog.dart';

/// Faint "Draw here!" hint shown on a blank canvas until the first touch.
/// Pre-extracted from the white background at bitmap resolution (1 image px =
/// 1 canvas px) so it lines up with the drawing grid.
const String kDrawHereGuideAsset = 'assets/draw_here_guide.png';
const int kDrawHereGuideWidth = 256;
const int kDrawHereGuideHeight = 257;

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

// Bitmap pixels per font pixel.
const double kMinTextScale = 1;
const double kMaxTextScale = 16;

// Snap to quarter turns / whole scales when close. Whole scales keep every
// font pixel the same size.
const double _rotationSnap = 0.09;
const double _scaleSnap = 0.12;

/// Undo history entry.
sealed class _Op {}

class _Stroke extends _Op {
  final int index;
  final double diameter;
  final List<Offset> points;

  _Stroke(this.index, this.diameter, this.points);
}

class _TextItem extends _Op {
  String text;
  TextMask mask;
  int index;
  Offset center;
  double scale;
  double rotation;

  _TextItem({
    required this.text,
    required this.index,
    required this.center,
    required this.scale,
  })  : rotation = 0,
        mask = rasterizeText(text);
}

/// In bitmap pixels. [size] is before rotation.
typedef CanvasTextBounds = ({Offset center, Size size, double rotation});

/// Holds bitmap drawing state for [DrawingCanvas].
///
/// Strokes and text are kept locally so undo can replay them over [_base]
/// (blank, or a loaded payload); only the flattened bitmap is ever sent.
///
/// New text stays selected (movable, recolorable) until [commitText] or the
/// next stroke.
///
/// The bitmap is portrait ([kBitmapWidth]×[kBitmapHeight]) by default and can
/// switch to landscape via [setLandscape], which rotates existing content 90°
/// so it stays put relative to the physical screen.
class DrawingCanvasController extends ChangeNotifier {
  int _width = kBitmapWidth;
  int _height = kBitmapHeight;
  Uint8List _base = Uint8List(kBitmapWidth * kBitmapHeight);
  Uint8List _pixels = Uint8List(kBitmapWidth * kBitmapHeight);
  final List<_Op> _ops = [];
  _Stroke? _active;
  _TextItem? _selected;

  // Everything under the selected text, so dragging it doesn't replay
  // every stroke.
  Uint8List? _belowSelected;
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
  int get strokeCount => _ops.whereType<_Stroke>().length;
  int get textCount => _ops.whereType<_TextItem>().length;
  bool get canUndo => _ops.isNotEmpty || _active != null;
  bool get hasSelectedText => _selected != null;
  String? get selectedText => _selected?.text;
  double get selectedTextScale => _selected?.scale ?? 1;

  CanvasTextBounds? get selectedTextBounds {
    final t = _selected;
    if (t == null) return null;
    return (
      center: t.center,
      size: Size(t.mask.width * t.scale, t.mask.height * t.scale),
      rotation: t.rotation,
    );
  }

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
    if (i < 0) return;
    _recolorSelected(i + 1);
    if (_selectedIndex == i + 1) return;
    _selectedIndex = i + 1;
    _bumpAndNotify();
  }

  /// With text selected this knocks it out in paper color.
  void selectEraser() {
    _recolorSelected(0);
    if (_selectedIndex == 0) return;
    _selectedIndex = 0;
    _bumpAndNotify();
  }

  void _recolorSelected(int index) {
    final t = _selected;
    if (t == null || t.index == index) return;
    t.index = index;
    _restampSelected();
  }

  void addText(String text) {
    if (text.trim().isEmpty) return;
    if (_active != null) endStroke();
    commitText();
    final mask = rasterizeText(text);
    // Biggest whole scale up to 4 that fits comfortably.
    final fit = math.min(
      _width * 0.8 / mask.width,
      _height * 0.3 / mask.height,
    );
    final item = _TextItem(
      text: text,
      index: _selectedIndex == 0 ? 1 : _selectedIndex,
      center: Offset(_width / 2, _height / 2),
      scale: fit.floorToDouble().clamp(kMinTextScale, 4.0),
    );
    _belowSelected = Uint8List.fromList(_pixels);
    _ops.add(item);
    _selected = item;
    _restampSelected();
  }

  /// Empty text deletes it.
  void editSelectedText(String text) {
    final t = _selected;
    if (t == null || t.text == text) return;
    if (text.trim().isEmpty) {
      _ops.remove(t);
      _selected = null;
      _rebuild();
      return;
    }
    t.text = text;
    t.mask = rasterizeText(text);
    _restampSelected();
  }

  void transformSelectedText({
    Offset? center,
    double? scale,
    double? rotation,
  }) {
    final t = _selected;
    if (t == null) return;
    if (center != null) {
      t.center = Offset(
        center.dx.clamp(0.0, _width.toDouble()),
        center.dy.clamp(0.0, _height.toDouble()),
      );
    }
    if (scale != null) {
      var s = scale.clamp(kMinTextScale, kMaxTextScale);
      if ((s - s.roundToDouble()).abs() < _scaleSnap) s = s.roundToDouble();
      t.scale = s;
    }
    if (rotation != null) {
      const quarter = math.pi / 2;
      var r = rotation % (2 * math.pi);
      final nearest = (r / quarter).roundToDouble() * quarter;
      if ((r - nearest).abs() < _rotationSnap) r = nearest % (2 * math.pi);
      t.rotation = r;
    }
    _restampSelected();
  }

  bool hitTestSelectedText(Offset bitmapPoint, {double slop = 8}) {
    final b = selectedTextBounds;
    if (b == null) return false;
    final d = bitmapPoint - b.center;
    final cos = math.cos(b.rotation);
    final sin = math.sin(b.rotation);
    final lx = d.dx * cos + d.dy * sin;
    final ly = -d.dx * sin + d.dy * cos;
    return lx.abs() <= b.size.width / 2 + slop &&
        ly.abs() <= b.size.height / 2 + slop;
  }

  void commitText() {
    if (_selected == null) return;
    _selected = null;
    _belowSelected = null;
    _bumpAndNotify();
  }

  Offset toBitmap(Offset local, Size canvasSize) =>
      _toBitmap(local, canvasSize);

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
    for (var i = 0; i < _ops.length; i++) {
      switch (_ops[i]) {
        case _Stroke s:
          _ops[i] =
              _Stroke(s.index, s.diameter, s.points.map(rotatePoint).toList());
        case _TextItem t:
          t.center = rotatePoint(t.center);
          t.rotation =
              (t.rotation + (ccw ? -math.pi / 2 : math.pi / 2)) % (2 * math.pi);
      }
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
    commitText();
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
      _ops.add(active);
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
    if (_ops.isEmpty) return;
    final last = _ops.removeLast();
    if (identical(last, _selected)) _selected = null;
    _rebuild();
  }

  void clear() {
    _active = null;
    _ops.clear();
    _selected = null;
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
    _ops.clear();
    _selected = null;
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
    _belowSelected = null;
    for (final op in [..._ops, if (_active != null) _active!]) {
      if (identical(op, _selected)) {
        _belowSelected = Uint8List.fromList(pixels);
      }
      _apply(pixels, op);
    }
    _pixels = pixels;
    _bumpAndNotify();
  }

  void _restampSelected() {
    final t = _selected;
    final below = _belowSelected;
    if (t == null || below == null || !identical(_ops.last, t)) {
      _rebuild();
      return;
    }
    final pixels = Uint8List.fromList(below);
    _apply(pixels, t);
    _pixels = pixels;
    _bumpAndNotify();
  }

  void _apply(Uint8List pixels, _Op op) {
    switch (op) {
      case _Stroke s:
        for (var i = 0; i < s.points.length; i++) {
          final from = s.points[i == 0 ? 0 : i - 1];
          _stamp(pixels, from, s.points[i], s.diameter, s.index);
        }
      case _TextItem t:
        stampMask(
          pixels,
          _width,
          _height,
          mask: t.mask.bits,
          maskWidth: t.mask.width,
          maskHeight: t.mask.height,
          cx: t.center.dx,
          cy: t.center.dy,
          scale: t.scale,
          rotation: t.rotation,
          index: t.index,
        );
    }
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

  // Selected text's transform when the current scale gesture began.
  // Reset whenever the finger count changes, otherwise the text jumps.
  double _gestureStartScale = 1;
  double _gestureStartRotation = 0;
  double _gestureBaseScale = 1;
  double _gestureBaseRotation = 0;
  int _gesturePointers = 0;

  void _rebaseline(ScaleUpdateDetails? d) {
    final b = widget.controller.selectedTextBounds;
    if (b == null) return;
    _gestureStartScale = widget.controller.selectedTextScale;
    _gestureStartRotation = b.rotation;
    _gestureBaseScale = d?.scale ?? 1;
    _gestureBaseRotation = d?.rotation ?? 0;
    _gesturePointers = d?.pointerCount ?? 0;
  }

  bool _editingText = false;

  Future<void> _editSelectedText() async {
    final controller = widget.controller;
    final current = controller.selectedText;
    if (current == null || _editingText) return;
    _editingText = true;
    final next = await showCanvasTextDialog(context, initial: current);
    _editingText = false;
    if (next != null && mounted) controller.editSelectedText(next);
  }

  // Tap inside to edit, tap outside to place.
  Widget _buildTextGestures(Size size, Widget child) {
    final controller = widget.controller;
    final toBitmap = controller.width / size.width;
    return GestureDetector(
      key: const Key('sketch_text_gestures'),
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) {
        final p = controller.toBitmap(d.localPosition, size);
        if (controller.hitTestSelectedText(p)) {
          _editSelectedText();
        } else {
          controller.commitText();
        }
      },
      onScaleStart: (_) => _rebaseline(null),
      onScaleUpdate: (d) {
        final b = controller.selectedTextBounds;
        if (b == null) return;
        if (d.pointerCount != _gesturePointers) _rebaseline(d);
        final pinching = d.pointerCount > 1 && _gestureBaseScale > 0;
        controller.transformSelectedText(
          center: b.center + d.focalPointDelta * toBitmap,
          scale: pinching
              ? _gestureStartScale * d.scale / _gestureBaseScale
              : null,
          rotation: pinching
              ? _gestureStartRotation + d.rotation - _gestureBaseRotation
              : null,
        );
      },
      child: child,
    );
  }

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
                final surface = RepaintBoundary(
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
                        ),
                      if (controller.selectedTextBounds case final bounds?)
                        IgnorePointer(
                          child: CustomPaint(
                            key: const Key('sketch_text_selection'),
                            painter: _TextSelectionPainter(
                              bounds: bounds,
                              scale: size.width / controller.width,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
                if (controller.hasSelectedText) {
                  return _buildTextGestures(size, surface);
                }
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
                  child: surface,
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
                  SizedBox(width: px(1)),
                  if (controller.hasSelectedText)
                    PixelButton(
                      key: const Key('canvas_text_done_button'),
                      color: PixelPalette.accent,
                      onPressed: controller.commitText,
                      child: Text(
                        'DONE',
                        style:
                            PixelText.label.copyWith(color: PixelPalette.paper),
                      ),
                    )
                  else
                    PixelButton(
                      key: const Key('canvas_text_button'),
                      onPressed: () =>
                          promptAndAddCanvasText(context, controller),
                      child: const Text('TEXT'),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(width: px(2)),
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

class _TextSelectionPainter extends CustomPainter {
  final CanvasTextBounds bounds;

  // Screen pixels per bitmap pixel.
  final double scale;

  const _TextSelectionPainter({required this.bounds, required this.scale});

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 4.0; // surface px
    const dash = 6.0;
    final w = bounds.size.width * scale + pad * 2;
    final h = bounds.size.height * scale + pad * 2;
    canvas.save();
    canvas.translate(bounds.center.dx * scale, bounds.center.dy * scale);
    canvas.rotate(bounds.rotation);
    final rect = Rect.fromCenter(center: Offset.zero, width: w, height: h);
    final paint = Paint()
      ..color = PixelPalette.accent
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    void dashed(Offset a, Offset b) {
      final len = (b - a).distance;
      final dir = (b - a) / len;
      for (var t = 0.0; t < len; t += dash * 2) {
        canvas.drawLine(a + dir * t, a + dir * math.min(t + dash, len), paint);
      }
    }

    dashed(rect.topLeft, rect.topRight);
    dashed(rect.topRight, rect.bottomRight);
    dashed(rect.bottomRight, rect.bottomLeft);
    dashed(rect.bottomLeft, rect.topLeft);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TextSelectionPainter old) =>
      old.bounds != bounds || old.scale != scale;
}
