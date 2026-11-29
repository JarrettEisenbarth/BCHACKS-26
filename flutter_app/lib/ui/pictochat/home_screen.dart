import 'package:flutter/widgets.dart';

import '../../drawing_model.dart' show kBitmapHeight, kBitmapWidth;
import '../../messenger_scope.dart';
import '../../widgets/inbox_tab.dart' show DecryptedDrawingView;
import '../pixel_icons.dart';
import '../pixel_theme.dart';
import '../pixelated_screen.dart';
import '../retro_bevel.dart';
import 'bottom_menu.dart';

const _quietStatusText = TextStyle(
  fontFamily: 'Minecraft',
  fontSize: 14,
  color: PictoPalette.wellBorder,
  height: 1.2,
);

/// Home screen reproducing the Nintendo DS shell from Figma `main` (`16:1319`)
/// with quiet status and a centered draw action.
class PictoHomeScreen extends StatelessWidget {
  final ValueChanged<PictoScreen> onNavigate;
  final Widget bottomMenu;

  const PictoHomeScreen({
    super.key,
    required this.onNavigate,
    required this.bottomMenu,
  });

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final session = ctrl.session;
    final localId = session.localUser.id;
    final received = session.messages.where(
      (m) => m.senderId != localId && !ctrl.isDismissed(m),
    );
    final latest = received.isEmpty
        ? null
        : received.reduce(
            (a, b) => a.timestamp.isAfter(b.timestamp) ? a : b,
          );

    final shell = Center(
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

                // Top screen with status and latest received sketch (nodes 18:1467, 18:1408).
                Positioned(
                  left: 44,
                  top: 59,
                  child: PixelatedRoundedPanel(
                    width: 300,
                    height: 240,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 24,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  session.localUser.user.name,
                                  key: const Key('home_name'),
                                  style: PictoText.handle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  '${session.nearbyPeers.length} nearby',
                                  key: const Key('home_nearby'),
                                  style: _quietStatusText,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${ctrl.unreadCount} unread',
                                  key: const Key('home_unread'),
                                  style: _quietStatusText,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          SizedBox(
                            key: Key(
                              latest == null
                                  ? 'home_no_sketch'
                                  : 'home_latest_sketch',
                            ),
                            width: 190 * kBitmapWidth / kBitmapHeight,
                            height: 190,
                            child: latest == null
                                ? const Center(
                                    child: Text(
                                      'no sketches yet',
                                      textAlign: TextAlign.center,
                                      style: _quietStatusText,
                                    ),
                                  )
                                : DecryptedDrawingView(
                                    session: session,
                                    message: latest,
                                    compactError: true,
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Bottom screen with DRAW / INBOX buttons (node 18:1391).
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

    final size = MediaQuery.sizeOf(context);
    if (size.width > size.height) {
      return Padding(
        padding: const EdgeInsets.only(right: 12, top: 8, bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: shell),
            const SizedBox(width: 8),
            bottomMenu,
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: shell),
        Padding(
          padding: const EdgeInsets.fromLTRB(36, 4, 36, 10),
          child: bottomMenu,
        ),
      ],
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
