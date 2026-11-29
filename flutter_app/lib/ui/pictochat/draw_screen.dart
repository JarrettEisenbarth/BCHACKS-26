import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../messenger_scope.dart';
import '../../widgets/drawing_canvas.dart';
import '../pixel_icons.dart';
import '../pixel_theme.dart';
import '../retro_bevel.dart';

/// Drawing screen matching Figma `draw` (`8:384`), adapted for both portrait
/// and landscape orientations.
class PictoDrawScreen extends StatefulWidget {
  final VoidCallback onTapRecipient;
  final Widget bottomMenu;

  const PictoDrawScreen({
    super.key,
    required this.onTapRecipient,
    required this.bottomMenu,
  });

  @override
  State<PictoDrawScreen> createState() => _PictoDrawScreenState();
}

class _PictoDrawScreenState extends State<PictoDrawScreen> {
  bool _penPopoverOpen = false;

  void _togglePenPopover() {
    setState(() => _penPopoverOpen = !_penPopoverOpen);
  }

  void _closePenPopover() {
    if (_penPopoverOpen) {
      setState(() => _penPopoverOpen = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final session = ctrl.session;
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;

    final recipient = ctrl.selectedRecipient;
    final hasUnicast = session.activeUnicast != null;
    final peers = session.nearbyPeers.length;
    final targetLabel = recipient != null
        ? recipient.displayName
        : (hasUnicast ? 'Broadcast ($peers)' : 'Mesh ($peers)');

    final usernameButton = GestureDetector(
      key: const Key('pixel_recipient_button'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _closePenPopover();
        widget.onTapRecipient();
      },
      child: Text(
        targetLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: PictoText.handle,
      ),
    );

    final syncLabel = Text(
      session.isSyncActive ? 'SYNC:$peers' : 'PAUSED',
      key: const Key('pixel_sync_status'),
      style: TextStyle(
        fontFamily: 'Minecraft',
        fontSize: 12,
        letterSpacing: 0.8,
        color:
            session.isSyncActive ? PixelPalette.success : PixelPalette.warning,
      ),
    );

    return ListenableBuilder(
      listenable: ctrl.canvas,
      builder: (context, _) {
        final canvas = ctrl.canvas;
        final canSend = canvas.hasContent && !ctrl.isSending;
        final sendLabel = ctrl.isSending
            ? '...'
            : (recipient == null && hasUnicast ? 'REPLACE' : 'SEND');

        final toolbar = _ToolStrip(
          controller: canvas,
          direction: landscape ? Axis.vertical : Axis.horizontal,
          onTapPen: () {
            if (!canvas.isEraser && !canvas.isEyedropper) {
              _togglePenPopover();
            } else {
              canvas.selectPen();
              _closePenPopover();
            }
          },
          onTapEraser: () {
            _closePenPopover();
            canvas.selectEraser();
          },
          onLongPressEraser: () {
            _closePenPopover();
            if (canvas.hasContent) {
              canvas.clearUndoable();
              ctrl.emitNotice('Canvas cleared');
            }
          },
          onTapEyedropper: () {
            _closePenPopover();
            canvas.setEyedropper(!canvas.isEyedropper);
          },
          onTapUndo: () {
            _closePenPopover();
            canvas.undo();
          },
          onTapRedo: () {
            _closePenPopover();
            canvas.redo();
          },
        );

        final canvasFrame = Container(
          decoration: BoxDecoration(
            color: PictoPalette.white,
            border: Border.all(color: PictoPalette.outline, width: 2.76),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Listener(
                        onPointerDown: (_) => _closePenPopover(),
                        child: DrawingCanvas(
                          controller: canvas,
                          adaptiveOrientation: true,
                          showToolbar: false,
                          fullBleed: true,
                          showDrawHereGuide: true,
                        ),
                      ),
                    ),
                    if (_penPopoverOpen)
                      Positioned(
                        left: 6,
                        top: 6,
                        child: _PenPopover(
                          controller: canvas,
                          onPicked: _closePenPopover,
                        ),
                      ),
                  ],
                ),
              ),
              _PaletteStrip(controller: canvas),
            ],
          ),
        );

        final sendBar = SizedBox(
          height: 52.56,
          child: RetroButton(
            key: const Key('pixel_send'),
            outlineWidth: 2.56,
            lightWidth: 2.78,
            darkWidth: 2.78,
            onPressed: canSend
                ? () {
                    _closePenPopover();
                    ctrl.sendSketch();
                  }
                : null,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(sendLabel, style: PictoText.sendButton),
                const SizedBox(width: 8),
                const FigmaSvg(
                  'assets/figma/send.svg',
                  width: 24.72,
                  height: 24.72,
                ),
              ],
            ),
          ),
        );

        if (landscape) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 44, child: toolbar),
                const SizedBox(width: 8),
                Expanded(child: canvasFrame),
                const SizedBox(width: 10),
                SizedBox(
                  width: 156,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      usernameButton,
                      const SizedBox(height: 2),
                      syncLabel,
                      const SizedBox(height: 8),
                      sendBar,
                      const SizedBox(height: 8),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: widget.bottomMenu,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(36, 8, 36, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: usernameButton),
                  const SizedBox(width: 8),
                  syncLabel,
                ],
              ),
              const SizedBox(height: 4),
              SizedBox(height: 39.5, child: toolbar),
              Expanded(child: canvasFrame),
              sendBar,
              const SizedBox(height: 14),
              widget.bottomMenu,
            ],
          ),
        );
      },
    );
  }
}

class _ToolStrip extends StatelessWidget {
  final DrawingCanvasController controller;
  final Axis direction;
  final VoidCallback onTapPen;
  final VoidCallback onTapEraser;
  final VoidCallback onLongPressEraser;
  final VoidCallback onTapEyedropper;
  final VoidCallback onTapUndo;
  final VoidCallback onTapRedo;

  const _ToolStrip({
    required this.controller,
    required this.direction,
    required this.onTapPen,
    required this.onTapEraser,
    required this.onLongPressEraser,
    required this.onTapEyedropper,
    required this.onTapUndo,
    required this.onTapRedo,
  });

  @override
  Widget build(BuildContext context) {
    final penSelected = !controller.isEraser && !controller.isEyedropper;
    final eraserSelected = controller.isEraser && !controller.isEyedropper;

    final buttons = <Widget>[
      _tool(
        key: const Key('tool_pen'),
        label: 'Pen',
        selected: penSelected,
        onPressed: onTapPen,
        child: const FigmaSvg(
          'assets/figma/tool_pen.svg',
          width: 20.08,
          height: 19.30,
        ),
      ),
      _tool(
        key: const Key('tool_eraser'),
        label: 'Eraser',
        selected: eraserSelected,
        onPressed: onTapEraser,
        onLongPress: onLongPressEraser,
        child: const FigmaSvg(
          'assets/figma/tool_eraser.svg',
          width: 19.95,
          height: 17.73,
        ),
      ),
      _tool(
        key: const Key('tool_text'),
        label: 'Text',
        onPressed: null,
        child: const FigmaSvg(
          'assets/figma/tool_text.svg',
          width: 16.85,
          height: 20.88,
        ),
      ),
      _tool(
        key: const Key('tool_eyedrop'),
        label: 'Eyedropper',
        selected: controller.isEyedropper,
        onPressed: onTapEyedropper,
        child: const PixelGlyph(PixelGlyphType.pipette, size: 25.06),
      ),
      _tool(
        key: const Key('tool_zoom_in'),
        label: 'Zoom in',
        onPressed: null,
        child: const FigmaSvg(
          'assets/figma/tool_zoom_in.svg',
          width: 25.39,
          height: 25.39,
        ),
      ),
      _tool(
        key: const Key('tool_zoom_out'),
        label: 'Zoom out',
        onPressed: null,
        child: const FigmaSvg(
          'assets/figma/tool_zoom_out.svg',
          width: 26.10,
          height: 26.10,
        ),
      ),
      _tool(
        key: const Key('pixel_undo'),
        label: 'Undo',
        onPressed: controller.canUndo ? onTapUndo : null,
        child: const FigmaSvg(
          'assets/figma/tool_undo.svg',
          width: 22.95,
          height: 22.95,
        ),
      ),
      _tool(
        key: const Key('tool_redo'),
        label: 'Redo',
        onPressed: controller.canRedo ? onTapRedo : null,
        child: const FigmaSvg(
          'assets/figma/tool_redo.svg',
          width: 15.34,
          height: 15.34,
          rotationRadians: -179.91 * math.pi / 180.0,
        ),
      ),
    ];

    return Flex(
      direction: direction,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final b in buttons) Expanded(child: b)],
    );
  }

  Widget _tool({
    required Key key,
    required String label,
    required Widget child,
    bool selected = false,
    VoidCallback? onPressed,
    VoidCallback? onLongPress,
  }) {
    return RetroButton(
      key: key,
      semanticLabel: label,
      selected: selected,
      outlineWidth: 3.2,
      lightWidth: 2.0,
      darkWidth: 2.0,
      onPressed: onPressed,
      onLongPress: onLongPress,
      child: FittedBox(fit: BoxFit.scaleDown, child: child),
    );
  }
}

/// 14-color ink strip pinned to the bottom of the canvas frame (Figma `palette`
/// `40:14046`).
class _PaletteStrip extends StatelessWidget {
  final DrawingCanvasController controller;

  const _PaletteStrip({required this.controller});

  @override
  Widget build(BuildContext context) {
    final selectedIdx = controller.selectedInkIndex;
    return SizedBox(
      height: 53,
      child: RetroBevel(
        outlineWidth: 2.58,
        lightWidth: 2.8,
        darkWidth: 2.8,
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8.5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < kSketchInkPalette.length; i++) ...[
              if (i > 0) const SizedBox(width: 3),
              Expanded(
                child: GestureDetector(
                  key: Key('palette_swatch_$i'),
                  onTap: () => controller.selectColor(kSketchInkPalette[i]),
                  child: Container(
                    decoration: BoxDecoration(
                      color: kSketchInkPalette[i],
                      border: Border.all(
                        color: (!controller.isEraser && selectedIdx == i + 1)
                            ? PictoPalette.outline
                            : PictoPalette.wellBorder,
                        width: (!controller.isEraser && selectedIdx == i + 1)
                            ? 3.2
                            : 2.2,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Bevelled popover opened by tapping the Pen tool again while active:
/// lets the user pick brush size (Fine/Medium/Bold) and ink color.
class _PenPopover extends StatelessWidget {
  final DrawingCanvasController controller;
  final VoidCallback onPicked;

  const _PenPopover({
    required this.controller,
    required this.onPicked,
  });

  @override
  Widget build(BuildContext context) {
    final selectedIdx = controller.selectedInkIndex;
    return RetroBevel(
      key: const Key('pixel_pen_popover'),
      outlineWidth: 2.5,
      lightWidth: 2.2,
      darkWidth: 2.2,
      padding: const EdgeInsets.all(8),
      child: SizedBox(
        width: 232,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'SIZE',
              style: TextStyle(
                fontFamily: 'Minecraft',
                fontSize: 10,
                color: PictoPalette.outline,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                for (var i = 0; i < kBrushSizes.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: SizedBox(
                      height: 34,
                      child: RetroButton(
                        key: Key('pen_size_${kBrushSizes[i].label}'),
                        selected:
                            controller.selectedDiameter == kBrushSizes[i].diameter,
                        outlineWidth: 2.0,
                        lightWidth: 1.8,
                        darkWidth: 1.8,
                        onPressed: () {
                          controller.selectDiameter(kBrushSizes[i].diameter);
                          onPicked();
                        },
                        child: Text(
                          kBrushSizes[i].label.toUpperCase(),
                          style: const TextStyle(
                            fontFamily: 'Minecraft',
                            fontSize: 10,
                            color: PictoPalette.outline,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'COLOR',
              style: TextStyle(
                fontFamily: 'Minecraft',
                fontSize: 10,
                color: PictoPalette.outline,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (var i = 0; i < kSketchInkPalette.length; i++)
                  GestureDetector(
                    key: Key('pen_popover_swatch_$i'),
                    onTap: () {
                      controller.selectColor(kSketchInkPalette[i]);
                      onPicked();
                    },
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: kSketchInkPalette[i],
                        border: Border.all(
                          color: (!controller.isEraser && selectedIdx == i + 1)
                              ? PictoPalette.outline
                              : PictoPalette.wellBorder,
                          width: (!controller.isEraser && selectedIdx == i + 1)
                              ? 3.0
                              : 2.0,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
