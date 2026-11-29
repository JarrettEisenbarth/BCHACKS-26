import 'dart:math' as math;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../drawing_model.dart';
import '../pixel_font.dart';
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

/// Max characters per text item.
const int kMaxCanvasTextLength = 64;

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

/// Range of the brush size slider, in bitmap pixels.
const double kMinBrushDiameter = 1.0;
const double kMaxBrushDiameter = 24.0;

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

/// Wipes everything before it (undoable clear).
class _Clear extends _Op {}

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
/// Strokes and text are kept locally so undo/redo can replay them over
/// [_base] (blank, or a loaded payload); only the flattened bitmap is ever
/// sent.
///
/// New text stays selected (movable, recolorable) until [commitText] or the
/// next stroke.
///
/// The bitmap is portrait ([kBitmapWidth]×[kBitmapHeight]) by default and can
/// switch to landscape via [setLandscape], which rotates existing content 90°
/// so it stays put relative to the physical screen.
class DrawingCanvasController extends ChangeNotifier {
  static const double minZoom = 1;
  static const double maxZoom = 6;

  int _width = kBitmapWidth;
  int _height = kBitmapHeight;
  Uint8List _base = Uint8List(kBitmapWidth * kBitmapHeight);
  Uint8List _pixels = Uint8List(kBitmapWidth * kBitmapHeight);
  final List<_Op> _ops = [];
  final List<_Op> _redo = [];
  _Stroke? _active;
  _TextItem? _selected;

  // Everything under the selected text, so dragging it doesn't replay
  // every stroke.
  Uint8List? _belowSelected;
  int _selectedIndex = 1;
  int _lastInkIndex = 1;
  bool _eyedropper = false;
  double _selectedDiameter = kBrushSizes[1].diameter;
  int _revision = 0;
  int _contentRevision = -1;
  bool _hasContent = false;
  double _zoom = 1;

  int get width => _width;
  int get height => _height;
  bool get isLandscape => _width > _height;
  Uint8List get pixels => _pixels;
  int get revision => _revision;
  int get strokeCount => _ops.whereType<_Stroke>().length;
  int get textCount => _ops.whereType<_TextItem>().length;
  bool get canUndo => _ops.isNotEmpty || _active != null;
  bool get canRedo => _redo.isNotEmpty;
  double get zoom => _zoom;
  bool get canZoomIn => _zoom < maxZoom;
  bool get canZoomOut => _zoom > minZoom;
  bool get hasSelectedText => _selected != null;
  String? get selectedText => _selected?.text;
  double get selectedTextScale => _selected?.scale ?? 1;
  Color get selectedTextColor =>
      Color(kBitmapPalette[_selected?.index ?? _selectedIndex]);

  CanvasTextBounds? get selectedTextBounds {
    final t = _selected;
    if (t == null) return null;
    // Empty text still gets a one-letter box so there's something to grab.
    final w = math.max(t.mask.width, kGlyphSize);
    final h = math.max(t.mask.height, kGlyphSize);
    return (
      center: t.center,
      size: Size(w * t.scale, h * t.scale),
      rotation: t.rotation,
    );
  }

  /// Caret after the last letter, in bitmap px relative to the text center
  /// (before rotation).
  Rect? get selectedTextCaret {
    final t = _selected;
    if (t == null) return null;
    final lines = t.text.split('\n');
    final g = kGlyphSize * t.scale;
    // Lines are centered, so the last one ends half its width right of center.
    final x = lines.last.runes.length * g / 2;
    final y = (lines.length / 2 - 1) * g;
    return Rect.fromLTWH(x, y, math.max(1.0, t.scale), g);
  }

  /// Bumped when the keyboard should open for the selected text.
  int get textEditRequest => _textEditRequest;
  int _textEditRequest = 0;

  void requestTextEdit() {
    if (_selected == null) return;
    _textEditRequest++;
    notifyListeners();
  }

  bool get isEraser => _selectedIndex == 0;
  bool get isEyedropper => _eyedropper;
  int get selectedInkIndex => _selectedIndex;
  double get selectedDiameter => _selectedDiameter;
  Color get selectedColor => Color(kBitmapPalette[_selectedIndex]);

  void setZoom(double zoom) {
    var next = zoom.clamp(minZoom, maxZoom);
    if (next < 1.05) next = minZoom;
    if (next == _zoom) return;
    _zoom = next;
    notifyListeners();
  }

  void zoomIn() => setZoom(_zoom * 1.5);
  void zoomOut() => setZoom(_zoom / 1.5);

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
    _recolorSelected(nextIndex);
    if (_selectedIndex == nextIndex && !_eyedropper) return;
    _selectedIndex = nextIndex;
    _lastInkIndex = nextIndex;
    _eyedropper = false;
    _bumpAndNotify();
  }

  void selectPen() {
    _recolorSelected(_lastInkIndex);
    if (_selectedIndex != 0 && !_eyedropper) return;
    _selectedIndex = _lastInkIndex;
    _eyedropper = false;
    _bumpAndNotify();
  }

  /// With text selected this knocks it out in paper color.
  void selectEraser() {
    _recolorSelected(0);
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

  void _recolorSelected(int index) {
    final t = _selected;
    if (t == null || t.index == index) return;
    t.index = index;
    _restampSelected();
  }

  /// Starts empty text and asks the canvas to open the keyboard. It goes in
  /// the top third so the keyboard doesn't cover it.
  void beginText() {
    _startText('');
    requestTextEdit();
  }

  void addText(String text) {
    if (text.trim().isEmpty) return;
    _startText(text);
  }

  void _startText(String text) {
    if (_active != null) endStroke();
    commitText();
    final item = _TextItem(
      text: text,
      index: _selectedIndex == 0 ? 1 : _selectedIndex,
      center: Offset(_width / 2, _height * 0.3),
      scale: 3,
    );
    _belowSelected = Uint8List.fromList(_pixels);
    _redo.clear();
    _ops.add(item);
    _selected = item;
    _restampSelected();
  }

  void editSelectedText(String text) {
    final t = _selected;
    if (t == null || t.text == text) return;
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

  /// Places the selected text. Text that's still blank is dropped.
  void commitText() {
    final t = _selected;
    if (t == null) return;
    if (t.text.trim().isEmpty) {
      _ops.remove(t);
      _selected = null;
      _rebuild();
      return;
    }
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
    _Stroke rotateStroke(_Stroke s) =>
        _Stroke(s.index, s.diameter, s.points.map(rotatePoint).toList());
    _Op rotateOp(_Op op) {
      switch (op) {
        case _Stroke s:
          return rotateStroke(s);
        case _TextItem t:
          t.center = rotatePoint(t.center);
          t.rotation =
              (t.rotation + (ccw ? -math.pi / 2 : math.pi / 2)) % (2 * math.pi);
          return t;
        case _Clear c:
          return c;
      }
    }

    for (final list in [_ops, _redo]) {
      for (var i = 0; i < list.length; i++) {
        list[i] = rotateOp(list[i]);
      }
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
    commitText();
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
    _redo.add(last);
    _rebuild();
  }

  void redo() {
    if (_redo.isEmpty) return;
    commitText();
    _ops.add(_redo.removeLast());
    _rebuild();
  }

  /// Clears the canvas as an undoable step (so Undo restores the sketch).
  void clearUndoable() {
    if (!hasContent && _active == null) return;
    _active = null;
    _selected = null;
    _redo.clear();
    _ops.add(_Clear());
    _rebuild();
  }

  void clear() {
    _active = null;
    _ops.clear();
    _redo.clear();
    _selected = null;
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
    _ops.clear();
    _redo.clear();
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
      case _Clear():
        pixels.fillRange(0, pixels.length, 0);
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

  /// Edge-to-edge sheet with no rounded frame (for full-screen layouts).
  final bool fullBleed;

  /// Show the [kDrawHereGuideAsset] hint (25% opacity, centered) on a blank
  /// canvas; it disappears for good as soon as someone touches the canvas.
  final bool showDrawHereGuide;

  const DrawingCanvas({
    super.key,
    required this.controller,
    this.adaptiveOrientation = false,
    this.fullBleed = false,
    this.showDrawHereGuide = false,
  });

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  int? _activePointerId;
  bool _guideDismissed = false;
  Offset _pan = Offset.zero;
  double _appliedZoom = 1;
  Size _viewport = Size.zero;
  final Map<int, Offset> _pointers = {};
  bool _pinching = false;
  double _pinchStartZoom = 1;
  Offset _pinchStartPan = Offset.zero;
  Offset _pinchStartFocal = Offset.zero;
  double _pinchStartDistance = 1;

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

  // Hidden field that feeds keystrokes straight into the selected text.
  final _textInput = TextEditingController();
  final _textFocus = FocusNode(debugLabel: 'canvas text');
  int _seenEditRequest = 0;
  final _caretOn = ValueNotifier(true);
  Timer? _caretTimer;

  @override
  void initState() {
    super.initState();
    _seenEditRequest = widget.controller.textEditRequest;
    _appliedZoom = widget.controller.zoom;
    widget.controller.addListener(_onControllerChanged);
    _textFocus.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(DrawingCanvas old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _seenEditRequest = widget.controller.textEditRequest;
      _appliedZoom = widget.controller.zoom;
      _pan = Offset.zero;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _caretTimer?.cancel();
    _caretOn.dispose();
    _textFocus.dispose();
    _textInput.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final c = widget.controller;
    if (c.zoom != _appliedZoom) {
      final center = _viewport.center(Offset.zero);
      final pan = center - (center - _pan) * (c.zoom / _appliedZoom);
      _pan = c.zoom == DrawingCanvasController.minZoom
          ? Offset.zero
          : _clampPan(pan, c.zoom);
      _appliedZoom = c.zoom;
    }
    if (c.textEditRequest != _seenEditRequest) {
      _seenEditRequest = c.textEditRequest;
      final text = c.selectedText ?? '';
      _textInput.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      if (_textFocus.hasFocus) {
        // Focused but the keyboard was closed (e.g. back button).
        SystemChannels.textInput.invokeMethod<void>('TextInput.show');
      } else {
        _textFocus.requestFocus();
      }
    } else if (!c.hasSelectedText && _textFocus.hasFocus) {
      _textFocus.unfocus();
    }
  }

  void _onFocusChanged() {
    _caretTimer?.cancel();
    _caretOn.value = true;
    if (_textFocus.hasFocus) {
      _caretTimer = Timer.periodic(
        const Duration(milliseconds: 530),
        (_) => _caretOn.value = !_caretOn.value,
      );
    }
    if (mounted) setState(() {});
  }

  // Text stays selected for moving/recoloring; DONE places it.
  void _closeKeyboard() => _textFocus.unfocus();

  Widget _buildHiddenTextField() => Positioned(
        left: 0,
        top: 0,
        width: 1,
        height: 1,
        child: IgnorePointer(
          child: Opacity(
            opacity: 0,
            child: EditableText(
              key: const Key('canvas_text_input'),
              controller: _textInput,
              focusNode: _textFocus,
              style: const TextStyle(fontSize: 1),
              cursorColor: const Color(0x00000000),
              backgroundCursorColor: const Color(0x00000000),
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\x20-\x7E]')),
                LengthLimitingTextInputFormatter(kMaxCanvasTextLength),
              ],
              onChanged: widget.controller.editSelectedText,
              onSubmitted: (_) => _closeKeyboard(),
            ),
          ),
        ),
      );

  // Tap the text to type, tap elsewhere to put the keyboard away.
  Widget _buildTextGestures(Size size, Widget child) {
    final controller = widget.controller;
    final toBitmap = controller.width / size.width / controller.zoom;
    return GestureDetector(
      key: const Key('sketch_text_gestures'),
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) {
        final p = controller.toBitmap(d.localPosition, size);
        if (controller.hitTestSelectedText(p)) {
          controller.requestTextEdit();
        } else {
          _closeKeyboard();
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

  Offset _clampPan(Offset pan, double zoom) {
    final minX = _viewport.width * (1 - zoom);
    final minY = _viewport.height * (1 - zoom);
    return Offset(
      pan.dx.clamp(minX, 0.0),
      pan.dy.clamp(minY, 0.0),
    );
  }

  void _rebaselinePinch() {
    final points = _pointers.values.take(2).toList();
    if (points.length < 2) return;
    _pinchStartZoom = widget.controller.zoom;
    _pinchStartPan = _pan;
    _pinchStartFocal = (points[0] + points[1]) / 2;
    _pinchStartDistance = (points[1] - points[0]).distance;
    if (_pinchStartDistance < 1) _pinchStartDistance = 1;
  }

  void _snapPinchOut() {
    if (widget.controller.zoom >= 1.05) return;
    _appliedZoom = DrawingCanvasController.minZoom;
    _pan = Offset.zero;
    widget.controller.setZoom(DrawingCanvasController.minZoom);
  }

  void _onPinchDown(PointerDownEvent event) {
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length == 2 && !widget.controller.hasSelectedText) {
      if (_activePointerId != null) {
        _activePointerId = null;
        widget.controller.cancelActiveStroke();
      }
      _pinching = true;
      _rebaselinePinch();
      setState(() {});
    } else if (_pinching && _pointers.length > 2) {
      _rebaselinePinch();
    }
  }

  void _onPinchMove(PointerMoveEvent event) {
    if (!_pointers.containsKey(event.pointer)) return;
    _pointers[event.pointer] = event.localPosition;
    if (!_pinching || _pointers.length < 2) return;
    final points = _pointers.values.take(2).toList();
    final focal = (points[0] + points[1]) / 2;
    final distance = (points[1] - points[0]).distance;
    final nextZoom = (_pinchStartZoom * distance / _pinchStartDistance).clamp(
        DrawingCanvasController.minZoom, DrawingCanvasController.maxZoom);
    final scaleRatio = nextZoom / _pinchStartZoom;
    final nextPan = focal - (_pinchStartFocal - _pinchStartPan) * scaleRatio;
    final pan = _clampPan(nextPan, nextZoom);
    if (nextZoom == widget.controller.zoom && pan == _pan) return;
    setState(() {
      _appliedZoom = nextZoom;
      _pan = pan;
    });
    widget.controller.setZoom(nextZoom);
    if (widget.controller.zoom == DrawingCanvasController.minZoom &&
        nextZoom != widget.controller.zoom) {
      _appliedZoom = DrawingCanvasController.minZoom;
      _pan = Offset.zero;
    }
  }

  void _onPinchEnd(PointerEvent event) {
    _pointers.remove(event.pointer);
    if (!_pinching) return;
    if (_pointers.length >= 2) {
      _rebaselinePinch();
      return;
    }
    _snapPinchOut();
    if (_pointers.isEmpty) _pinching = false;
  }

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
      _appliedZoom = DrawingCanvasController.minZoom;
      _pan = Offset.zero;
      widget.controller.setZoom(DrawingCanvasController.minZoom);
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
                              caret: _textFocus.hasFocus
                                  ? controller.selectedTextCaret
                                  : null,
                              caretColor: controller.selectedTextColor,
                              caretOn: _caretOn,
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
                    if (_pinching || _activePointerId != null) return;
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
                  _viewport = Size(area.maxWidth, area.maxHeight);
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: ClipRect(
                          child: Listener(
                            behavior: HitTestBehavior.translucent,
                            onPointerDown: _onPinchDown,
                            onPointerMove: _onPinchMove,
                            onPointerUp: _onPinchEnd,
                            onPointerCancel: _onPinchEnd,
                            child: Transform(
                              key: const Key('sketch_zoom_transform'),
                              transform: Matrix4.identity()
                                ..translateByDouble(_pan.dx, _pan.dy, 0, 1)
                                ..scaleByDouble(controller.zoom,
                                    controller.zoom, controller.zoom, 1),
                              child: Center(child: sheet),
                            ),
                          ),
                        ),
                      ),
                      _buildHiddenTextField(),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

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
  final Rect? caret;
  final Color caretColor;
  final ValueNotifier<bool> caretOn;

  // Screen pixels per bitmap pixel.
  final double scale;

  _TextSelectionPainter({
    required this.bounds,
    required this.scale,
    required this.caret,
    required this.caretColor,
    required this.caretOn,
  }) : super(repaint: caretOn);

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
    final c = caret;
    if (c != null && caretOn.value) {
      canvas.drawRect(
        Rect.fromLTWH(
          c.left * scale,
          c.top * scale,
          math.max(2.0, c.width * scale),
          c.height * scale,
        ),
        Paint()..color = caretColor,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TextSelectionPainter old) =>
      old.bounds != bounds ||
      old.scale != scale ||
      old.caret != caret ||
      old.caretColor != caretColor;
}
