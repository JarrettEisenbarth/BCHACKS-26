import 'package:flutter/widgets.dart';

import '../pixel_icons.dart';
import '../pixel_theme.dart';
import '../retro_bevel.dart';

/// Top-level screens in the Pictochat UI.
enum PictoScreen { home, draw, inbox, settings }

/// Four-cell bevelled navigation bar matching Figma `bottom menu thing`
/// (`58:14575` / `67:15192`). Renders horizontally in portrait and vertically
/// in landscape.
class PictoBottomMenu extends StatelessWidget {
  final PictoScreen current;
  final int unreadCount;
  final Axis direction;
  final ValueChanged<PictoScreen> onSelect;

  const PictoBottomMenu({
    super.key,
    required this.current,
    required this.unreadCount,
    required this.onSelect,
    this.direction = Axis.horizontal,
  });

  @override
  Widget build(BuildContext context) {
    final isHorizontal = direction == Axis.horizontal;
    final items = [
      (
        screen: PictoScreen.home,
        key: const Key('nav_home'),
        label: 'Home',
        icon: const PixelGlyph(PixelGlyphType.home, size: 34),
      ),
      (
        screen: PictoScreen.draw,
        key: const Key('nav_draw'),
        label: 'Draw',
        icon: const FigmaSvg(
          'assets/figma/nav_pencil.svg',
          width: 38.35,
          height: 37.76,
        ),
      ),
      (
        screen: PictoScreen.inbox,
        key: const Key('nav_inbox'),
        label: 'Inbox',
        icon: _InboxIconWithBadge(unreadCount: unreadCount),
      ),
      (
        screen: PictoScreen.settings,
        key: const Key('nav_settings'),
        label: 'Settings',
        icon: const PixelGlyph(PixelGlyphType.settingsCog, size: 29.34),
      ),
    ];

    final children = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (i > 0) {
        children.add(
          ColoredBox(
            color: PictoPalette.outline,
            child: SizedBox(
              width: isHorizontal ? 2.9 : double.infinity,
              height: isHorizontal ? double.infinity : 2.9,
            ),
          ),
        );
      }
      children.add(
        Expanded(
          child: RetroButton(
            key: item.key,
            semanticLabel: item.label,
            selected: current == item.screen,
            outlineWidth: 0,
            lightWidth: 2.3,
            darkWidth: 2.0,
            onPressed: () => onSelect(item.screen),
            child: item.icon,
          ),
        ),
      );
    }

    return Container(
      height: isHorizontal ? 55 : null,
      width: isHorizontal ? null : 58,
      decoration: BoxDecoration(
        color: PictoPalette.face,
        border: Border.all(color: PictoPalette.outline, width: 2.63),
      ),
      child: Flex(
        direction: direction,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _InboxIconWithBadge extends StatelessWidget {
  final int unreadCount;

  const _InboxIconWithBadge({required this.unreadCount});

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        const PixelGlyph(PixelGlyphType.mailSharp, size: 32.5),
        if (unreadCount > 0)
          Positioned(
            top: -4,
            right: -10,
            child: Container(
              key: const Key('nav_inbox_badge'),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: PixelPalette.danger,
                border: Border.all(color: PictoPalette.outline, width: 1.5),
              ),
              child: Text(
                '$unreadCount',
                style: const TextStyle(
                  fontFamily: 'Minecraft',
                  fontSize: 9,
                  color: PictoPalette.white,
                  height: 1.1,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
