import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quickstart/drawing_model.dart';

void main() {
  group('DrawingPayload & stroke normalization', () {
    test('serializes and parses normalized strokes across untyped Maps', () {
      const original = DrawingPayload(
        aspectRatio: 0.75,
        strokes: [
          DrawingStroke(
            colorValue: 0xFF1D4ED8,
            strokeWidth: 0.016,
            points: [
              DrawingPoint(0.123456, 0.25),
              DrawingPoint(0.5, 0.875432),
            ],
          ),
        ],
      );

      final json = original.toJson();
      expect(json['type'], 'sketch');
      expect(json['ar'], 0.75);

      // Simulate Ditto CBOR/JSON untyped Map<Object?, Object?> roundtrip.
      final untyped = <Object?, Object?>{
        'type': json['type'],
        'v': json['v'],
        'ar': json['ar'],
        'strokes': <Object?>[
          <Object?, Object?>{
            'c': 0xFF1D4ED8,
            'w': 0.016,
            'p': <Object?>[
              <Object?>[0.123456, 0.25],
              <Object?>[0.5, 0.875432],
            ],
          },
        ],
      };

      final parsed = DrawingPayload.tryParse(untyped);
      expect(parsed, isNotNull);
      expect(parsed!.aspectRatio, 0.75);
      expect(parsed.strokes.length, 1);
      expect(parsed.strokes.first.colorValue, 0xFF1D4ED8);
      expect(parsed.strokes.first.strokeWidth, 0.016);
      expect(parsed.strokes.first.points, [
        const DrawingPoint(0.1235, 0.25),
        const DrawingPoint(0.5, 0.8754),
      ]);
    });

    test('clamps out-of-bounds coordinates and non-finite aspect ratios', () {
      const point = DrawingPoint(-0.4, 1.8);
      expect(point.toJson(), [0.0, 1.0]);

      const payload = DrawingPayload(
        aspectRatio: double.nan,
        strokes: [],
      );
      expect(payload.toJson()['ar'], 1.0);
    });

    test('tryParse returns null for non-sketch objects', () {
      expect(DrawingPayload.tryParse('plain string'), isNull);
      expect(DrawingPayload.tryParse(const {'hello': 'world'}), isNull);
      expect(
        DrawingPayload.tryParse(const {
          'strokes': ['not-a-stroke-map'],
        }),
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
