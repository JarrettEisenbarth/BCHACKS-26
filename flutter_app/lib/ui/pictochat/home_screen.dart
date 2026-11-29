import 'package:flutter/widgets.dart';

import '../pixel_icons.dart';
import '../pixel_theme.dart';
import '../pixelated_screen.dart';
import '../retro_bevel.dart';
import 'bottom_menu.dart';

/// Home screen reproducing the Nintendo DS shell from Figma `main` (`16:1319`).
class PictoHomeScreen extends StatelessWidget {
  final ValueChanged<PictoScreen> onNavigate;

  const PictoHomeScreen({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(
        fit: BoxFit.contain,
        child: ClipRect(
          child: SizedBox(
            width: 393,
            height: 670,
            child: Stack(
              children: [
                // DS shell body & bevelled hinge framing (node 18:1407, y - 100).
                const Positioned(
                  left: -6,
                  top: 0,
                  width: 401,
                  height: 660,
                  child: ColoredBox(color: PictoPalette.shell),
                ),
                const Positioned(
                  left: 30,
                  top: 320,
                  width: 326,
                  height: 14,
                  child: ColoredBox(color: PictoPalette.shellShade),
                ),
                const Positioned(
                  left: -11,
                  top: 646,
                  width: 440,
                  height: 14,
                  child: ColoredBox(color: PictoPalette.shellShade),
                ),
                const Positioned(
                  left: -45,
                  top: 10,
                  width: 440,
                  height: 14,
                  child: ColoredBox(color: PictoPalette.shellShade),
                ),
                const Positioned(
                  left: -4,
                  top: 20,
                  width: 14,
                  height: 640,
                  child: ColoredBox(color: PictoPalette.shellShade),
                ),
                const Positioned(
                  left: 380,
                  top: 17,
                  width: 14,
                  height: 643,
                  child: ColoredBox(color: PictoPalette.shellShade),
                ),
                const Positioned(
                  left: 30,
                  top: 334,
                  width: 330,
                  height: 6,
                  child: ColoredBox(color: PictoPalette.shellDeep),
                ),
                const Positioned(
                  left: -2,
                  top: 0,
                  width: 397,
                  height: 10,
                  child: ColoredBox(color: PictoPalette.shellDeep),
                ),
                const Positioned(
                  left: -6,
                  top: 660,
                  width: 405,
                  height: 10,
                  child: ColoredBox(color: PictoPalette.shellDeep),
                ),
                const Positioned(
                  left: 17,
                  top: 375,
                  width: 6,
                  height: 250,
                  child: ColoredBox(color: PictoPalette.hinge),
                ),
                const Positioned(
                  left: 370,
                  top: 380,
                  width: 6,
                  height: 250,
                  child: ColoredBox(color: PictoPalette.hinge),
                ),
                const Positioned(
                  left: 353,
                  top: 300,
                  width: 7,
                  height: 40,
                  child: ColoredBox(color: PictoPalette.shellDeep),
                ),
                const Positioned(
                  left: 30,
                  top: 300,
                  width: 6,
                  height: 40,
                  child: ColoredBox(color: PictoPalette.shellDeep),
                ),
                const Positioned(
                  left: -4,
                  top: 300,
                  width: 40,
                  height: 6,
                  child: ColoredBox(color: PictoPalette.shellDeep),
                ),
                const Positioned(
                  left: 356,
                  top: 300,
                  width: 58,
                  height: 6,
                  child: ColoredBox(color: PictoPalette.shellDeep),
                ),

                // Camera lens dot (node 18:1389).
                Positioned(
                  left: 188,
                  top: 20,
                  child: Image.asset(
                    'assets/figma/camera_dot.png',
                    width: 20,
                    height: 19,
                    filterQuality: FilterQuality.none,
                    isAntiAlias: false,
                    excludeFromSemantics: true,
                  ),
                ),

                // Top screen with app title (nodes 18:1467, 18:1408).
                const Positioned(
                  left: 44,
                  top: 59,
                  child: PixelatedRoundedPanel(
                    width: 300,
                    height: 240,
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 18),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Mesh Sketch',
                            textAlign: TextAlign.center,
                            style: PictoText.logo,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Bottom screen with DRAW / INBOX / SETTINGS buttons (node 18:1391).
                Positioned(
                  left: 46,
                  top: 379,
                  child: PixelatedRoundedPanel(
                    width: 300,
                    height: 240,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _HomeMenuButton(
                            key: const Key('home_draw'),
                            label: 'DRAW',
                            glyph: PixelGlyphType.penSquare,
                            glyphSize: 25.1,
                            onPressed: () => onNavigate(PictoScreen.draw),
                          ),
                          const SizedBox(height: 11),
                          _HomeMenuButton(
                            key: const Key('home_inbox'),
                            label: 'INBOX',
                            glyph: PixelGlyphType.mailSharp,
                            glyphSize: 26.1,
                            onPressed: () => onNavigate(PictoScreen.inbox),
                          ),
                          const SizedBox(height: 11),
                          _HomeMenuButton(
                            key: const Key('home_settings'),
                            label: 'SETTINGS',
                            glyph: PixelGlyphType.settingsCog,
                            glyphSize: 22.6,
                            onPressed: () => onNavigate(PictoScreen.settings),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeMenuButton extends StatelessWidget {
  final String label;
  final PixelGlyphType glyph;
  final double glyphSize;
  final VoidCallback onPressed;

  const _HomeMenuButton({
    super.key,
    required this.label,
    required this.glyph,
    required this.glyphSize,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 206,
      height: 54,
      child: RetroButton(
        outlineWidth: 5.0,
        lightWidth: 4.1,
        darkWidth: 3.3,
        onPressed: onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: PictoText.button),
            const SizedBox(width: 10),
            PixelGlyph(glyph, size: glyphSize),
          ],
        ),
      ),
    );
  }
}
