import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// 24×24 pixel-grid icons defined as rectangle layers in the Figma spec.
enum PixelGlyphType {
  home,
  mailSharp,
  settingsCog,
  penSquare,
  pipette,
  checkboxSharp,
}

/// Renders one of the Figma 24×24 pixel-grid rectangle icons without
/// anti-aliasing.
class PixelGlyph extends StatelessWidget {
  final PixelGlyphType type;
  final double size;
  final Color color;

  const PixelGlyph(
    this.type, {
    super.key,
    required this.size,
    this.color = const Color(0xFF000000),
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _PixelGlyphPainter(_rectsFor(type), color),
      ),
    );
  }

  static List<Rect> _rectsFor(PixelGlyphType type) => switch (type) {
        PixelGlyphType.home => _homeRects,
        PixelGlyphType.mailSharp => _mailSharpRects,
        PixelGlyphType.settingsCog => _settingsCogRects,
        PixelGlyphType.penSquare => _penSquareRects,
        PixelGlyphType.pipette => _pipetteRects,
        PixelGlyphType.checkboxSharp => _checkboxSharpRects,
      };
}

class _PixelGlyphPainter extends CustomPainter {
  final List<Rect> rects;
  final Color color;

  const _PixelGlyphPainter(this.rects, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 24.0;
    final sy = size.height / 24.0;
    final paint = Paint()
      ..color = color
      ..isAntiAlias = false;
    for (final r in rects) {
      final left = r.left * sx;
      final top = r.top * sy;
      final w = (r.width * sx).clamp(1.0, size.width);
      final h = (r.height * sy).clamp(1.0, size.height);
      canvas.drawRect(Rect.fromLTWH(left, top, w, h), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PixelGlyphPainter old) =>
      old.rects != rects || old.color != color;
}

/// Label followed by an icon whose box is centred on the label's cap height.
///
/// Anchors to the text baseline rather than the line box, because the line
/// box depends on per-platform font metrics while the baseline and cap height
/// come from the glyph outlines.
class PictoIconLabel extends StatelessWidget {
  /// Dogica capitals are 7 of its 8 pixel rows (7/8 em).
  static const double capHeightRatio = 0.875;

  final String label;
  final TextStyle style;
  final Widget icon;
  final double iconSize;
  final double gap;

  const PictoIconLabel({
    super.key,
    required this.label,
    required this.style,
    required this.icon,
    required this.iconSize,
    required this.gap,
  });

  @override
  Widget build(BuildContext context) {
    final capHeight = (style.fontSize ?? 14) * capHeightRatio;
    return Text.rich(
      TextSpan(
        text: label,
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Padding(
              padding: EdgeInsets.only(left: gap),
              child: SizedBox(
                width: iconSize,
                height: capHeight,
                child: OverflowBox(
                  maxWidth: iconSize,
                  maxHeight: iconSize,
                  child: icon,
                ),
              ),
            ),
          ),
        ],
      ),
      style: style,
      maxLines: 1,
      softWrap: false,
    );
  }
}

/// Thin wrapper around [SvgPicture.asset] that preserves the SVG's root
/// dimensions and avoids stretching.
class FigmaSvg extends StatelessWidget {
  final String asset;
  final double width;
  final double height;
  final double? rotationRadians;

  const FigmaSvg(
    this.asset, {
    super.key,
    required this.width,
    required this.height,
    this.rotationRadians,
  });

  @override
  Widget build(BuildContext context) {
    Widget svg = SizedBox(
      width: width,
      height: height,
      child: SvgPicture.asset(
        asset,
        width: width,
        height: height,
        fit: BoxFit.contain,
      ),
    );
    if (rotationRadians != null) {
      svg = Transform.rotate(angle: rotationRadians!, child: svg);
    }
    return svg;
  }
}

const List<Rect> _homeRects = [
  Rect.fromLTRB(4, 20, 20, 22),
  Rect.fromLTRB(20, 10, 22, 20),
  Rect.fromLTRB(2, 10, 4, 20),
  Rect.fromLTRB(4, 8, 6, 10),
  Rect.fromLTRB(6, 6, 8, 8),
  Rect.fromLTRB(8, 4, 10, 6),
  Rect.fromLTRB(10, 2, 14, 4),
  Rect.fromLTRB(14, 4, 16, 6),
  Rect.fromLTRB(16, 6, 18, 8),
  Rect.fromLTRB(18, 8, 20, 10),
  Rect.fromLTRB(8, 14, 10, 20),
  Rect.fromLTRB(10, 12, 14, 14),
  Rect.fromLTRB(14, 14, 16, 20),
];

const List<Rect> _mailSharpRects = [
  Rect.fromLTRB(6, 8, 8, 10),
  Rect.fromLTRB(8, 10, 10, 12),
  Rect.fromLTRB(16, 8, 18, 10),
  Rect.fromLTRB(14, 10, 16, 12),
  Rect.fromLTRB(10, 12, 14, 14),
  Rect.fromLTRB(2, 6, 4, 18),
  Rect.fromLTRB(20, 6, 22, 18),
  Rect.fromLTRB(2, 4, 22, 6),
  Rect.fromLTRB(2, 18, 22, 20),
];

const List<Rect> _settingsCogRects = [
  Rect.fromLTRB(9, 0, 15, 2),
  Rect.fromLTRB(9, 22, 15, 24),
  Rect.fromLTRB(0, 9, 2, 15),
  Rect.fromLTRB(22, 9, 24, 15),
  Rect.fromLTRB(9, 2, 11, 6),
  Rect.fromLTRB(13, 18, 15, 22),
  Rect.fromLTRB(2, 13, 6, 15),
  Rect.fromLTRB(18, 9, 22, 11),
  Rect.fromLTRB(13, 2, 15, 6),
  Rect.fromLTRB(9, 18, 11, 22),
  Rect.fromLTRB(2, 9, 6, 11),
  Rect.fromLTRB(18, 13, 22, 15),
  Rect.fromLTRB(7, 4, 9, 6),
  Rect.fromLTRB(15, 4, 17, 6),
  Rect.fromLTRB(15, 18, 17, 20),
  Rect.fromLTRB(7, 18, 9, 20),
  Rect.fromLTRB(2, 2, 7, 4),
  Rect.fromLTRB(17, 2, 22, 4),
  Rect.fromLTRB(17, 20, 22, 22),
  Rect.fromLTRB(2, 20, 7, 22),
  Rect.fromLTRB(2, 2, 4, 7),
  Rect.fromLTRB(20, 2, 22, 7),
  Rect.fromLTRB(20, 17, 22, 22),
  Rect.fromLTRB(2, 17, 4, 22),
  Rect.fromLTRB(4, 7, 6, 9),
  Rect.fromLTRB(18, 7, 20, 9),
  Rect.fromLTRB(18, 15, 20, 17),
  Rect.fromLTRB(4, 15, 6, 17),
  Rect.fromLTRB(10, 8, 14, 10),
  Rect.fromLTRB(10, 14, 14, 16),
  Rect.fromLTRB(8, 10, 10, 14),
  Rect.fromLTRB(14, 10, 16, 14),
];

const List<Rect> _penSquareRects = [
  Rect.fromLTRB(5, 3, 11, 5),
  Rect.fromLTRB(3, 5, 5, 19),
  Rect.fromLTRB(19, 13, 21, 19),
  Rect.fromLTRB(5, 19, 19, 21),
  Rect.fromLTRB(8, 10, 10, 16),
  Rect.fromLTRB(10, 14, 14, 16),
  Rect.fromLTRB(10, 8, 12, 10),
  Rect.fromLTRB(12, 6, 14, 8),
  Rect.fromLTRB(14, 4, 16, 6),
  Rect.fromLTRB(16, 2, 18, 4),
  Rect.fromLTRB(18, 4, 20, 6),
  Rect.fromLTRB(20, 6, 22, 8),
  Rect.fromLTRB(18, 8, 20, 10),
  Rect.fromLTRB(16, 10, 18, 12),
  Rect.fromLTRB(14, 12, 16, 14),
  Rect.fromLTRB(10, 12, 12, 14),
];

const List<Rect> _pipetteRects = [
  Rect.fromLTRB(3, 15, 5, 19),
  Rect.fromLTRB(5, 19, 9, 21),
  Rect.fromLTRB(5, 13, 7, 15),
  Rect.fromLTRB(9, 17, 11, 19),
  Rect.fromLTRB(7, 11, 9, 13),
  Rect.fromLTRB(11, 15, 13, 17),
  Rect.fromLTRB(9, 9, 11, 11),
  Rect.fromLTRB(13, 13, 15, 15),
  Rect.fromLTRB(11, 7, 13, 9),
  Rect.fromLTRB(9, 5, 11, 7),
  Rect.fromLTRB(11, 3, 13, 5),
  Rect.fromLTRB(13, 5, 15, 7),
  Rect.fromLTRB(15, 3, 17, 5),
  Rect.fromLTRB(17, 1, 19, 3),
  Rect.fromLTRB(19, 3, 21, 5),
  Rect.fromLTRB(21, 5, 23, 7),
  Rect.fromLTRB(19, 7, 21, 9),
  Rect.fromLTRB(17, 9, 19, 11),
  Rect.fromLTRB(19, 11, 21, 13),
  Rect.fromLTRB(17, 13, 19, 15),
  Rect.fromLTRB(13, 9, 15, 11),
  Rect.fromLTRB(15, 11, 17, 13),
  Rect.fromLTRB(1, 19, 3, 23),
  Rect.fromLTRB(1, 21, 5, 23),
];

const List<Rect> _checkboxSharpRects = [
  Rect.fromLTRB(2, 2, 22, 4),
  Rect.fromLTRB(2, 20, 22, 22),
  Rect.fromLTRB(2, 4, 4, 20),
  Rect.fromLTRB(20, 4, 22, 20),
];
