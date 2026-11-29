import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../drawing_model.dart';

/// Pixel-art palette. Keep UI colors here instead of inline hex values.
abstract final class PixelPalette {
  static const ink = Color(0xFF0F172A);
  static const paper = Color(0xFFFAFBFD);
  static const surface = Color(0xFFEEF2F6);
  static const panel = Color(0xFFFFFFFF);
  static const outline = Color(0xFF0F172A);
  static const muted = Color(0xFF64748B);
  static const accent = Color(0xFF1D4ED8);
  static const success = Color(0xFF059669);
  static const warning = Color(0xFFD97706);
  static const danger = Color(0xFFE11D48);
  static const shadow = Color(0xFF0F172A);
  static const scrim = Color(0xFF0F172A);
}

/// Text styles. Swap [family] for a bundled pixel font (see pubspec `fonts:`)
/// — bundle it as an asset, never fetch at runtime (the app runs offline).
abstract final class PixelText {
  static const String family = 'monospace';

  static const title = TextStyle(
    fontFamily: family,
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: PixelPalette.ink,
    height: 1.2,
  );
  static const body = TextStyle(
    fontFamily: family,
    fontSize: 14,
    color: PixelPalette.ink,
    height: 1.3,
  );
  static const label = TextStyle(
    fontFamily: family,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: PixelPalette.ink,
    letterSpacing: 0.5,
  );
  static const caption = TextStyle(
    fontFamily: family,
    fontSize: 11,
    color: PixelPalette.muted,
  );
}

/// Size of one "art pixel", matched to the drawing canvas grid
/// (screen width / [kBitmapWidth]) and snapped to whole physical pixels so
/// edges stay crisp. On a 1080px-wide phone one art pixel = 3 physical px.
@immutable
class PixelScale {
  /// Logical pixels per art pixel.
  final double unit;

  const PixelScale(this.unit);

  factory PixelScale.fromMetrics({
    required double logicalWidth,
    required double devicePixelRatio,
  }) {
    final physicalWidth = logicalWidth * devicePixelRatio;
    final physicalPerArt = math.max(1, (physicalWidth / kBitmapWidth).floor());
    return PixelScale(physicalPerArt / devicePixelRatio);
  }

  static PixelScale of(BuildContext context) => PixelScale.fromMetrics(
        logicalWidth: MediaQuery.sizeOf(context).width,
        devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      );

  /// Converts art pixels to logical pixels.
  double call(num artPixels) => artPixels * unit;

  /// Rounds a logical distance to the nearest whole art pixel.
  double snap(double logical) =>
      unit <= 0 ? logical : (logical / unit).roundToDouble() * unit;

  @override
  bool operator ==(Object other) => other is PixelScale && other.unit == unit;

  @override
  int get hashCode => unit.hashCode;
}
