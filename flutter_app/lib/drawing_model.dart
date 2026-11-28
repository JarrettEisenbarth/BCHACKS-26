import 'dart:math' as math;

/// A normalized 2D point within a drawing canvas (`0.0` to `1.0` on each axis).
class DrawingPoint {
  final double x;
  final double y;

  const DrawingPoint(this.x, this.y);

  /// Clamps coordinates to `[0.0, 1.0]` and rounds to 4 decimal places so
  /// serialized stroke payloads stay compact over BLE / P2P mesh links.
  static double _compact(double value) {
    if (value.isNaN || value.isInfinite) return 0.0;
    final clamped = value.clamp(0.0, 1.0);
    return (clamped * 10000).roundToDouble() / 10000;
  }

  List<double> toJson() => [_compact(x), _compact(y)];

  static DrawingPoint? tryFromDynamic(Object? raw) {
    if (raw is List && raw.length >= 2) {
      final rx = raw[0];
      final ry = raw[1];
      if (rx is num && ry is num) {
        return DrawingPoint(_compact(rx.toDouble()), _compact(ry.toDouble()));
      }
    } else if (raw is Map) {
      final rx = raw['x'];
      final ry = raw['y'];
      if (rx is num && ry is num) {
        return DrawingPoint(_compact(rx.toDouble()), _compact(ry.toDouble()));
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DrawingPoint &&
          _compact(x) == _compact(other.x) &&
          _compact(y) == _compact(other.y);

  @override
  int get hashCode => Object.hash(_compact(x), _compact(y));
}

/// A continuous finger stroke drawn on screen.
///
/// [strokeWidth] is stored normalized relative to the canvas `shortestSide` so
/// line weight scales proportionally across phone and tablet screens.
class DrawingStroke {
  final int colorValue;
  final double strokeWidth;
  final List<DrawingPoint> points;

  const DrawingStroke({
    required this.colorValue,
    required this.strokeWidth,
    required this.points,
  });

  static double _compactWidth(double value) {
    if (value.isNaN || value.isInfinite) return 0.01;
    final clamped = value.clamp(0.002, 0.2);
    return (clamped * 10000).roundToDouble() / 10000;
  }

  Map<String, dynamic> toJson() => {
        'c': colorValue,
        'w': _compactWidth(strokeWidth),
        'p': points.map((pt) => pt.toJson()).toList(),
      };

  static DrawingStroke? tryFromDynamic(Object? raw) {
    if (raw is! Map) return null;
    final rawColor = raw['c'] ?? raw['color'];
    final rawWidth = raw['w'] ?? raw['strokeWidth'] ?? 0.012;
    final rawPoints = raw['p'] ?? raw['points'];

    if (rawColor is! num || rawWidth is! num || rawPoints is! List) {
      return null;
    }

    final parsedPoints = <DrawingPoint>[];
    for (final item in rawPoints) {
      final pt = DrawingPoint.tryFromDynamic(item);
      if (pt != null) {
        parsedPoints.add(pt);
      }
    }
    if (parsedPoints.isEmpty) return null;

    return DrawingStroke(
      colorValue: rawColor.toInt(),
      strokeWidth: _compactWidth(rawWidth.toDouble()),
      points: List.unmodifiable(parsedPoints),
    );
  }
}

/// Complete vector drawing payload synced inside `Message.drawing`.
class DrawingPayload {
  static const int currentVersion = 1;

  final int version;

  /// Width-to-height ratio of the source canvas so previews preserve geometry
  /// without stretching across devices with different screen proportions.
  final double aspectRatio;
  final List<DrawingStroke> strokes;

  const DrawingPayload({
    this.version = currentVersion,
    this.aspectRatio = 1.0,
    required this.strokes,
  });

  bool get isEmpty => strokes.isEmpty;
  bool get isNotEmpty => strokes.isNotEmpty;

  int get totalPoints =>
      strokes.fold<int>(0, (sum, stroke) => sum + stroke.points.length);

  static double _sanitizeAspect(double ratio) {
    if (ratio.isNaN || ratio.isInfinite || ratio <= 0) return 1.0;
    final clamped = ratio.clamp(0.25, 4.0);
    return (clamped * 1000).roundToDouble() / 1000;
  }

  Map<String, dynamic> toJson() => {
        'type': 'sketch',
        'v': version,
        'ar': _sanitizeAspect(aspectRatio),
        'strokes': strokes.map((s) => s.toJson()).toList(),
      };

  /// Safely parses a [DrawingPayload] from Ditto's untyped `Map` / JSON object,
  /// returning `null` if [raw] is not a valid sketch structure.
  static DrawingPayload? tryParse(Object? raw) {
    if (raw is DrawingPayload) return raw;
    if (raw is! Map) return null;

    final rawStrokes = raw['strokes'];
    if (rawStrokes is! List) return null;

    final parsedStrokes = <DrawingStroke>[];
    for (final s in rawStrokes) {
      final stroke = DrawingStroke.tryFromDynamic(s);
      if (stroke != null) {
        parsedStrokes.add(stroke);
      }
    }

    // Distinguish an empty sketch (`{'type': 'sketch', 'strokes': []}`) from an
    // arbitrary map that happened to contain non-parseable stroke data.
    if (parsedStrokes.isEmpty &&
        rawStrokes.isNotEmpty &&
        raw['type'] != 'sketch') {
      return null;
    }

    final rawVersion = raw['v'];
    final rawAspect = raw['ar'] ?? raw['aspectRatio'];

    return DrawingPayload(
      version: rawVersion is int ? rawVersion : currentVersion,
      aspectRatio:
          rawAspect is num ? _sanitizeAspect(rawAspect.toDouble()) : 1.0,
      strokes: List.unmodifiable(parsedStrokes),
    );
  }

  /// Computes the largest centered rectangle inside [bounds] that preserves
  /// [aspectRatio].
  static ({double left, double top, double width, double height}) fitInside(
    double boundsWidth,
    double boundsHeight,
    double aspectRatio,
  ) {
    final safeAspect = _sanitizeAspect(aspectRatio);
    if (boundsWidth <= 0 || boundsHeight <= 0) {
      return (left: 0, top: 0, width: 0, height: 0);
    }
    final boundsAspect = boundsWidth / boundsHeight;
    late final double width;
    late final double height;
    if (boundsAspect > safeAspect) {
      height = boundsHeight;
      width = height * safeAspect;
    } else {
      width = boundsWidth;
      height = math.max(1.0, width / safeAspect);
    }
    return (
      left: (boundsWidth - width) / 2,
      top: (boundsHeight - height) / 2,
      width: width,
      height: height,
    );
  }
}
