import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Fixed bitmap size: 9:16 portrait. Scales exactly 3x onto 1080x1920 screens.
const int kBitmapWidth = 360;
const int kBitmapHeight = 640;

/// Palette entries per drawing (index 0 is always paper).
const int kMaxPaletteSize = 16;

/// Upper bound on RLE bytes (before base64) accepted for send/parse, keeping
/// mesh documents small enough to relay over BLE.
const int kMaxEncodedBytes = 64 * 1024;

const int _maxDimension = 2048;

/// Raster drawing synced inside `Message.drawing`.
///
/// Each pixel stores a palette index (`0` = paper). Serialized as run-length
/// encoded indices (index byte + LEB128 run length) in base64, so mostly-blank
/// sketches stay a few KB.
class DrawingPayload {
  static const int currentVersion = 2;
  static const String typeTag = 'bitmap';

  final int width;
  final int height;

  /// ARGB colors; `palette[0]` is the paper color.
  final List<int> palette;

  /// Row-major palette indices, `width * height` long.
  final Uint8List pixels;

  DrawingPayload({
    required this.width,
    required this.height,
    required this.palette,
    required this.pixels,
  })  : assert(pixels.length == width * height),
        assert(palette.isNotEmpty && palette.length <= kMaxPaletteSize);

  factory DrawingPayload.blank({required List<int> palette}) => DrawingPayload(
        width: kBitmapWidth,
        height: kBitmapHeight,
        palette: palette,
        pixels: Uint8List(kBitmapWidth * kBitmapHeight),
      );

  double get aspectRatio => width / height;

  bool get isEmpty => !pixels.any((p) => p != 0);
  bool get isNotEmpty => !isEmpty;

  /// RLE bytes (before base64).
  late final Uint8List rle = encodeRle(pixels);

  int get encodedSize => rle.length;

  Map<String, dynamic> toJson() => {
        'type': typeTag,
        'v': currentVersion,
        'w': width,
        'h': height,
        'pal': palette,
        'rle': base64Encode(rle),
      };

  static final Expando<DrawingPayload> _parseCache = Expando();

  /// Parses a bitmap payload from Ditto's untyped `Map`, returning `null` for
  /// anything malformed (wrong type, bad dimensions, corrupt RLE, out-of-range
  /// palette indices).
  static DrawingPayload? tryParse(Object? raw) {
    if (raw is DrawingPayload) return raw;
    if (raw is! Map) return null;
    final cached = _parseCache[raw];
    if (cached != null) return cached;

    if (raw['type'] != typeTag) return null;
    final w = raw['w'];
    final h = raw['h'];
    final rawPalette = raw['pal'];
    final rawRle = raw['rle'];
    if (w is! int || h is! int || rawPalette is! List || rawRle is! String) {
      return null;
    }
    if (w <= 0 || h <= 0 || w > _maxDimension || h > _maxDimension) {
      return null;
    }
    if (rawPalette.isEmpty || rawPalette.length > kMaxPaletteSize) return null;
    final palette = <int>[];
    for (final c in rawPalette) {
      if (c is! num) return null;
      palette.add(c.toInt());
    }

    final Uint8List bytes;
    try {
      bytes = base64Decode(rawRle);
    } on FormatException {
      return null;
    }
    if (bytes.length > kMaxEncodedBytes) return null;

    final pixels = decodeRle(bytes, w * h, palette.length);
    if (pixels == null) return null;

    final payload = DrawingPayload(
      width: w,
      height: h,
      palette: List.unmodifiable(palette),
      pixels: pixels,
    );
    _parseCache[raw] = payload;
    return payload;
  }

  /// Encodes [pixels] as `(index, LEB128 runLength)` pairs.
  static Uint8List encodeRle(Uint8List pixels) {
    final out = BytesBuilder(copy: false);
    var i = 0;
    while (i < pixels.length) {
      final value = pixels[i];
      var run = 1;
      while (i + run < pixels.length && pixels[i + run] == value) {
        run++;
      }
      out.addByte(value);
      var n = run;
      while (n >= 0x80) {
        out.addByte((n & 0x7F) | 0x80);
        n >>= 7;
      }
      out.addByte(n);
      i += run;
    }
    return out.takeBytes();
  }

  /// Decodes [bytes] into exactly [length] pixels, or `null` if corrupt.
  static Uint8List? decodeRle(Uint8List bytes, int length, int paletteLength) {
    final pixels = Uint8List(length);
    var pos = 0;
    var i = 0;
    while (i < bytes.length) {
      final value = bytes[i++];
      if (value >= paletteLength) return null;
      var run = 0;
      var shift = 0;
      while (true) {
        if (i >= bytes.length || shift > 28) return null;
        final b = bytes[i++];
        run |= (b & 0x7F) << shift;
        if (b & 0x80 == 0) break;
        shift += 7;
      }
      if (run <= 0 || pos + run > length) return null;
      if (value != 0) pixels.fillRange(pos, pos + run, value);
      pos += run;
    }
    return pos == length ? pixels : null;
  }

  /// Computes the largest centered rectangle inside the bounds that preserves
  /// [aspectRatio].
  static ({double left, double top, double width, double height}) fitInside(
    double boundsWidth,
    double boundsHeight,
    double aspectRatio,
  ) {
    if (boundsWidth <= 0 || boundsHeight <= 0 || aspectRatio <= 0) {
      return (left: 0, top: 0, width: 0, height: 0);
    }
    final boundsAspect = boundsWidth / boundsHeight;
    late final double width;
    late final double height;
    if (boundsAspect > aspectRatio) {
      height = boundsHeight;
      width = height * aspectRatio;
    } else {
      width = boundsWidth;
      height = math.max(1.0, width / aspectRatio);
    }
    return (
      left: (boundsWidth - width) / 2,
      top: (boundsHeight - height) / 2,
      width: width,
      height: height,
    );
  }
}

/// Paints a round-brush line from `(x0, y0)` to `(x1, y1)` (bitmap pixel
/// coordinates) into [pixels] with palette [index].
void stampSegment(
  Uint8List pixels,
  int width,
  int height, {
  required double x0,
  required double y0,
  required double x1,
  required double y1,
  required double diameter,
  required int index,
}) {
  final r = math.max(0.5, diameter / 2);
  final dx = x1 - x0;
  final dy = y1 - y0;
  final dist = math.sqrt(dx * dx + dy * dy);
  final steps = math.max(1, (dist / math.max(0.5, r * 0.5)).ceil());
  for (var s = 0; s <= steps; s++) {
    final t = s / steps;
    _stampDisc(pixels, width, height, x0 + dx * t, y0 + dy * t, r, index);
  }
}

void _stampDisc(
  Uint8List pixels,
  int width,
  int height,
  double cx,
  double cy,
  double r,
  int index,
) {
  final r2 = r * r;
  final yStart = math.max(0, (cy - r).floor());
  final yEnd = math.min(height - 1, (cy + r).ceil());
  for (var y = yStart; y <= yEnd; y++) {
    final py = y + 0.5 - cy;
    final py2 = py * py;
    if (py2 > r2) continue;
    final half = math.sqrt(r2 - py2);
    final xStart = math.max(0, (cx - half - 0.5).ceil());
    final xEnd = math.min(width - 1, (cx + half - 0.5).floor());
    if (xEnd >= xStart) {
      pixels.fillRange(y * width + xStart, y * width + xEnd + 1, index);
    }
  }
  // Guarantee the pixel under the brush center is set for tiny brushes.
  final px = cx.floor();
  final py = cy.floor();
  if (px >= 0 && px < width && py >= 0 && py < height) {
    pixels[py * width + px] = index;
  }
}

/// Draws [mask] into [pixels] centered on (cx, cy), scaled and rotated
/// (clockwise, radians). Walks destination pixels and samples the mask
/// nearest-neighbor, so there are no holes and edges stay hard.
void stampMask(
  Uint8List pixels,
  int width,
  int height, {
  required Uint8List mask,
  required int maskWidth,
  required int maskHeight,
  required double cx,
  required double cy,
  required double scale,
  required double rotation,
  required int index,
}) {
  if (maskWidth <= 0 || maskHeight <= 0 || scale <= 0) return;
  final cos = math.cos(rotation);
  final sin = math.sin(rotation);
  final hw = maskWidth * scale / 2;
  final hh = maskHeight * scale / 2;
  // Axis-aligned bounds of the rotated rectangle.
  final ex = (hw * cos).abs() + (hh * sin).abs();
  final ey = (hw * sin).abs() + (hh * cos).abs();
  final xStart = math.max(0, (cx - ex).floor());
  final xEnd = math.min(width - 1, (cx + ex).ceil());
  final yStart = math.max(0, (cy - ey).floor());
  final yEnd = math.min(height - 1, (cy + ey).ceil());
  final inv = 1 / scale;
  final mcx = maskWidth / 2;
  final mcy = maskHeight / 2;
  for (var y = yStart; y <= yEnd; y++) {
    final dy = y + 0.5 - cy;
    final row = y * width;
    for (var x = xStart; x <= xEnd; x++) {
      final dx = x + 0.5 - cx;
      final mx = ((dx * cos + dy * sin) * inv + mcx).floor();
      final my = ((-dx * sin + dy * cos) * inv + mcy).floor();
      if (mx < 0 || my < 0 || mx >= maskWidth || my >= maskHeight) continue;
      if (mask[my * maskWidth + mx] != 0) pixels[row + x] = index;
    }
  }
}
