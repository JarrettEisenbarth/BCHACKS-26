import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quickstart/drawing_model.dart';

const _palette = [0xFFFAFBFD, 0xFF0F172A, 0xFF1D4ED8, 0xFFE11D48];

DrawingPayload _withLine({int index = 2, double diameter = 6}) {
  final payload = DrawingPayload.blank(palette: _palette);
  stampSegment(
    payload.pixels,
    payload.width,
    payload.height,
    x0: 40,
    y0: 60,
    x1: 300,
    y1: 500,
    diameter: diameter,
    index: index,
  );
  return payload;
}

/// Simulates Ditto's untyped CBOR/JSON roundtrip.
Map<Object?, Object?> _untyped(Map<String, dynamic> json) =>
    (jsonDecode(jsonEncode(json)) as Map).cast<Object?, Object?>();

void main() {
  group('DrawingPayload bitmap', () {
    test('blank canvas is empty and encodes to a few bytes', () {
      final blank = DrawingPayload.blank(palette: _palette);
      expect(blank.width, kBitmapWidth);
      expect(blank.height, kBitmapHeight);
      expect(blank.isEmpty, isTrue);
      expect(blank.encodedSize, lessThan(8));

      final parsed = DrawingPayload.tryParse(_untyped(blank.toJson()))!;
      expect(parsed.isEmpty, isTrue);
    });

    test('roundtrips pixels and palette through untyped Maps', () {
      final original = _withLine();
      expect(original.isNotEmpty, isTrue);

      final json = original.toJson();
      expect(json['type'], 'bitmap');
      expect(json['v'], DrawingPayload.currentVersion);

      final parsed = DrawingPayload.tryParse(_untyped(json))!;
      expect(parsed.width, original.width);
      expect(parsed.height, original.height);
      expect(parsed.palette, _palette);
      expect(parsed.pixels, original.pixels);
    });

    test('typical line drawing stays small on the wire', () {
      final payload = _withLine(diameter: 12);
      expect(payload.encodedSize, lessThan(8 * 1024));
    });

    test('stampSegment paints the brush and clips at edges', () {
      final payload = DrawingPayload.blank(palette: _palette);
      stampSegment(
        payload.pixels,
        payload.width,
        payload.height,
        x0: -20,
        y0: 10.5,
        x1: 20,
        y1: 10.5,
        diameter: 3,
        index: 3,
      );
      expect(payload.pixels[10 * kBitmapWidth + 0], 3);
      expect(payload.pixels[10 * kBitmapWidth + 20], 3);
      expect(payload.pixels[10 * kBitmapWidth + 30], 0);
      expect(payload.pixels[20 * kBitmapWidth + 5], 0);
    });

    test('tiny brush still marks the pixel under a tap', () {
      final payload = DrawingPayload.blank(palette: _palette);
      stampSegment(
        payload.pixels,
        payload.width,
        payload.height,
        x0: 100.1,
        y0: 200.9,
        x1: 100.1,
        y1: 200.9,
        diameter: 0.1,
        index: 1,
      );
      expect(payload.pixels[200 * kBitmapWidth + 100], 1);
    });

    test('RLE encodes long runs with multi-byte lengths', () {
      final pixels = Uint8List(100000)..fillRange(50000, 100000, 2);
      final rle = DrawingPayload.encodeRle(pixels);
      expect(rle.length, lessThan(10));
      expect(DrawingPayload.decodeRle(rle, 100000, 3), pixels);
    });

    test('tryParse rejects legacy vector and malformed payloads', () {
      final good = _withLine().toJson();

      expect(DrawingPayload.tryParse(null), isNull);
      expect(DrawingPayload.tryParse('hello'), isNull);
      expect(
        DrawingPayload.tryParse({'type': 'sketch', 'strokes': []}),
        isNull,
      );
      expect(DrawingPayload.tryParse({...good, 'type': 'other'}), isNull);
      expect(DrawingPayload.tryParse({...good, 'w': 0}), isNull);
      expect(DrawingPayload.tryParse({...good, 'w': 99999}), isNull);
      // Dimensions no longer match the RLE length.
      expect(DrawingPayload.tryParse({...good, 'h': 10}), isNull);
      expect(DrawingPayload.tryParse({...good, 'rle': '!!notbase64'}), isNull);
      expect(DrawingPayload.tryParse({...good, 'pal': []}), isNull);
      // Pixel index 2 exceeds a 2-entry palette.
      expect(
        DrawingPayload.tryParse({...good, 'pal': _palette.sublist(0, 2)}),
        isNull,
      );
    });

    test('fitInside preserves aspect ratio centered within bounds', () {
      final wideBounds = DrawingPayload.fitInside(400, 200, 1.0);
      expect(wideBounds.width, 200);
      expect(wideBounds.height, 200);
      expect(wideBounds.left, 100);
      expect(wideBounds.top, 0);

      final tallBounds = DrawingPayload.fitInside(200, 400, 2.0);
      expect(tallBounds.width, 200);
      expect(tallBounds.height, 100);
      expect(tallBounds.left, 0);
      expect(tallBounds.top, 150);
    });
  });
}
