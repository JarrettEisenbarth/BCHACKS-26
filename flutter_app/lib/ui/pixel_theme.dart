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

/// Pictochat Figma design tokens.
abstract final class PictoPalette {
  static const background = Color(0xFFC4D2D2);
  static const shell = Color(0xFF7FAFB1);
  static const shellShade = Color(0xFF628383);
  static const shellDeep = Color(0xFF3A524F);
  static const hinge = Color(0xFF629696);
  static const screen = Color(0xFFDBF0F2);
  static const bezel = Color(0xFF343A3A);
  static const face = Color(0xFFB5BFBE);
  static const bevelLight = Color(0xFFEBF0F1);
  static const bevelDark = Color(0xFF83908F);
  static const titleBar = Color(0xFF00687F);
  static const well = Color(0xFFEBF0F1);
  static const wellBorder = Color(0xFF404646);
  static const outline = Color(0xFF000000);
  static const white = Color(0xFFFFFFFF);
  static const danger = Color(0xFFE11D48);
  static const success = Color(0xFF059669);
  static const warning = Color(0xFFD97706);
}

/// Pictochat Figma typography (all bundled offline under `assets/fonts/`).
abstract final class PictoText {
  static const button = TextStyle(
    fontFamily: 'Dogica',
    fontSize: 17.2,
    letterSpacing: -3.44,
    color: PictoPalette.outline,
    height: 1.1,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const sendButton = TextStyle(
    fontFamily: 'Dogica',
    fontSize: 16.7,
    letterSpacing: -3.34,
    color: PictoPalette.outline,
    height: 1.1,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const handle = TextStyle(
    fontFamily: 'Minecraft',
    fontSize: 20,
    letterSpacing: 1.4,
    color: PictoPalette.outline,
    height: 1.2,
  );
  static const winTitle = TextStyle(
    fontFamily: 'Minecraft',
    fontSize: 16,
    letterSpacing: 1.0,
    color: PictoPalette.white,
    height: 1.2,
  );
  static const body = TextStyle(
    fontFamily: 'Minecraft',
    fontSize: 14,
    color: PictoPalette.outline,
    height: 1.25,
  );
  static const caption = TextStyle(
    fontFamily: 'Minecraft',
    fontSize: 12,
    color: PictoPalette.wellBorder,
    height: 1.25,
  );
  static const smallButton = TextStyle(
    fontFamily: 'Minecraft',
    fontSize: 15,
    letterSpacing: 0.6,
    color: PictoPalette.outline,
    height: 1.0,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const tag = TextStyle(
    fontFamily: 'Minecraft',
    fontSize: 12,
    letterSpacing: 0.4,
    color: PictoPalette.white,
    height: 1.0,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const logo = TextStyle(
    fontFamily: 'Redaction50',
    fontSize: 60,
    color: PictoPalette.outline,
    height: 1.15,
  );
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
