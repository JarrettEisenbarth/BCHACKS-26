import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'pixel_icons.dart';
import 'pixel_theme.dart';
import 'retro_bevel.dart';

/// Retro Win95-style window frame matching Figma `window` (`67:15054`).
class RetroWindow extends StatelessWidget {
  final String title;
  final Widget child;
  final bool minimized;
  final int badgeCount;
  final Key? badgeKey;
  final Key? minimizeKey;
  final Key? maximizeKey;
  final Key? closeKey;
  final VoidCallback? onMinimize;
  final VoidCallback? onMaximize;
  final VoidCallback? onClose;

  const RetroWindow({
    super.key,
    required this.title,
    required this.child,
    this.minimized = false,
    this.badgeCount = 0,
    this.badgeKey,
    this.minimizeKey,
    this.maximizeKey,
    this.closeKey,
    this.onMinimize,
    this.onMaximize,
    this.onClose,
    this.fillTitle = false,
  });

  /// When the window is given more height than it needs (e.g. stretched to
  /// match a taller neighbour), grow the title bar instead of leaving a gap.
  /// Requires a bounded height.
  final bool fillTitle;

  @override
  Widget build(BuildContext context) {
    final titleBar = Padding(
      padding: const EdgeInsets.fromLTRB(2.2, 2.0, 2.2, 0),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        alignment: Alignment.centerLeft,
        color: PictoPalette.titleBar,
        padding: const EdgeInsets.fromLTRB(12, 6, 7, 6),
        child: Row(
          children: [
            Expanded(
              child: Text(title, style: PictoText.winTitle),
            ),
            if (badgeCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                key: badgeKey,
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: PictoPalette.white,
                  border: Border.all(
                    color: PictoPalette.outline,
                    width: 2,
                  ),
                ),
                child: Text(
                  '$badgeCount',
                  style: const TextStyle(
                    fontFamily: 'Minecraft',
                    fontSize: 13,
                    color: PictoPalette.titleBar,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (onMinimize != null)
              WindowControlButton(
                key: minimizeKey,
                label: 'Minimize',
                onPressed: onMinimize,
                child: const Align(
                  alignment: Alignment(0, 0.55),
                  child: SizedBox(
                    width: 14,
                    height: 2.5,
                    child: ColoredBox(color: PictoPalette.outline),
                  ),
                ),
              ),
            if (onMaximize != null) ...[
              const SizedBox(width: 4),
              WindowControlButton(
                key: maximizeKey,
                label: 'Maximize',
                onPressed: onMaximize,
                child: const PixelGlyph(
                  PixelGlyphType.checkboxSharp,
                  size: 16,
                ),
              ),
            ],
            if (onClose != null) ...[
              const SizedBox(width: 4),
              WindowControlButton(
                key: closeKey,
                label: 'Close',
                onPressed: onClose,
                child: const FigmaSvg(
                  'assets/figma/window_close_plus.svg',
                  width: 16,
                  height: 16,
                  rotationRadians: -math.pi / 4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    final body = Container(
      margin: const EdgeInsets.fromLTRB(9, 5, 9, 9),
      decoration: BoxDecoration(
        color: PictoPalette.well,
        border: Border.all(color: PictoPalette.wellBorder, width: 2),
      ),
      child: child,
    );
    return RetroBevel(
      outlineWidth: 2.0,
      lightWidth: 2.5,
      darkWidth: 2.5,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (fillTitle) Expanded(child: titleBar) else titleBar,
          if (!minimized)
            if (fillTitle) body else Flexible(child: body),
        ],
      ),
    );
  }
}

/// Small square title-bar button (minimize / maximize / close).
class WindowControlButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final Widget child;

  const WindowControlButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 30,
      height: 30,
      child: RetroButton(
        semanticLabel: label,
        outlineWidth: 2.0,
        lightWidth: 1.4,
        darkWidth: 1.4,
        onPressed: onPressed,
        child: child,
      ),
    );
  }
}
