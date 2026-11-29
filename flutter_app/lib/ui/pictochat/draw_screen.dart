import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../messenger_scope.dart';
import '../../sound_effects.dart';
import '../../widgets/drawing_canvas.dart';
import '../pixel_icons.dart';
import '../pixel_theme.dart';
import '../retro_bevel.dart';

/// Drawing screen matching Figma `draw` (`8:384`), adapted for both portrait
/// and landscape orientations.
class PictoDrawScreen extends StatefulWidget {
  final VoidCallback onTapRecipient;
  final VoidCallback onSend;
  final Widget bottomMenu;

  const PictoDrawScreen({
    super.key,
    required this.onTapRecipient,
    required this.onSend,
    required this.bottomMenu,
  });

  @override
  State<PictoDrawScreen> createState() => _PictoDrawScreenState();
}

class _PictoDrawScreenState extends State<PictoDrawScreen> {
  bool _penPopoverOpen = false;

  void _setPenPopover(bool open, {bool silent = false}) {
    if (_penPopoverOpen == open) return;
    if (!silent) SoundEffects.play(open ? Sfx.hiOpen : Sfx.hiClose);
    setState(() => _penPopoverOpen = open);
  }

  void _togglePenPopover() => _setPenPopover(!_penPopoverOpen);

  void _closePenPopover() => _setPenPopover(false);

  /// Tool press: closes the popover if open (hiclose), else plain press sound.
  void _toolPress() {
    if (_penPopoverOpen) {
      _closePenPopover();
    } else {
      SoundEffects.play(Sfx.openHold);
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
        ? (recipient.displayName.startsWith('@')
            ? recipient.displayName
            : '@${recipient.displayName}')
        : (hasUnicast ? 'Broadcast ($peers)' : 'Mesh ($peers)');

    final usernameButton = GestureDetector(
      key: const Key('pixel_recipient_button'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _setPenPopover(false, silent: true);
        widget.onTapRecipient();
      },
      child: RetroBevel(
        outlineWidth: 2.2,
        lightWidth: 2.0,
        darkWidth: 2.0,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: SizedBox(
          width: double.infinity,
          child: Text(
            targetLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: PictoText.handle,
          ),
        ),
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
            : (recipient == null && hasUnicast ? 'BROADCAST' : 'SEND');

        final toolbar = _ToolStrip(
          controller: canvas,
          direction: landscape ? Axis.vertical : Axis.horizontal,
          onTapPen: () {
            if (!canvas.isEraser && !canvas.isEyedropper) {
              _togglePenPopover();
            } else {
              canvas.selectPen();
              _toolPress();
            }
          },
          onTapEraser: () {
            _toolPress();
            canvas.selectEraser();
          },
          onLongPressEraser: () {
            _toolPress();
            if (canvas.hasContent) {
              canvas.clearUndoable();
              ctrl.emitNotice('Canvas cleared');
            }
          },
          onTapText: () {
            _toolPress();
            canvas.hasSelectedText ? canvas.commitText() : canvas.beginText();
          },
          onTapEyedropper: () {
            _toolPress();
            canvas.setEyedropper(!canvas.isEyedropper);
          },
          onTapZoomIn: () {
            _toolPress();
            canvas.zoomIn();
          },
          onTapZoomOut: () {
            _toolPress();
            canvas.zoomOut();
          },
          onTapUndo: () {
            _toolPress();
            canvas.undo();
          },
          onTapRedo: () {
            _toolPress();
            canvas.redo();
          },
        );

        final canvasFrame = Container(
          decoration: BoxDecoration(
            color: PictoPalette.white,
            border: Border.all(color: PictoPalette.outline, width: 2.76),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  onPointerDown: (_) => _closePenPopover(),
                  child: DrawingCanvas(
                    controller: canvas,
                    adaptiveOrientation: true,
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
                    _toolPress();
                    widget.onSend();
                  }
                : null,
            child: PictoIconLabel(
              label: sendLabel,
              style: PictoText.sendButton,
              iconSize: 24.72,
              gap: 8,
              icon: const FigmaSvg(
                'assets/figma/send.svg',
                width: 24.72,
                height: 24.72,
              ),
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
  final VoidCallback onTapText;
  final VoidCallback onTapEyedropper;
  final VoidCallback onTapZoomIn;
  final VoidCallback onTapZoomOut;
  final VoidCallback onTapUndo;
  final VoidCallback onTapRedo;

  const _ToolStrip({
    required this.controller,
    required this.direction,
    required this.onTapPen,
    required this.onTapEraser,
    required this.onLongPressEraser,
    required this.onTapText,
    required this.onTapEyedropper,
    required this.onTapZoomIn,
    required this.onTapZoomOut,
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
        label: controller.hasSelectedText ? 'Done' : 'Text',
        selected: controller.hasSelectedText,
        onPressed: onTapText,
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
        onPressed: controller.canZoomIn ? onTapZoomIn : null,
        child: const FigmaSvg(
          'assets/figma/tool_zoom_in.svg',
          width: 25.39,
          height: 25.39,
        ),
      ),
      _tool(
        key: const Key('tool_zoom_out'),
        label: 'Zoom out',
        onPressed: controller.canZoomOut ? onTapZoomOut : null,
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

/// Bevelled popover opened by tapping the Pen tool again while active:
/// lets the user pick brush size (slider) and ink color.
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
            _BrushSizeSlider(controller: controller),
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

/// Drag or tap from tiny (left) to big (right). Snaps to whole bitmap pixels
/// and shows a live dot of the current brush.
class _BrushSizeSlider extends StatelessWidget {
  final DrawingCanvasController controller;

  const _BrushSizeSlider({required this.controller});

  static const double _thumbWidth = 12;
  static const double _previewBox = 28;

  void _update(double dx, double width) {
    final travel = width - _thumbWidth;
    final t = ((dx - _thumbWidth / 2) / travel).clamp(0.0, 1.0);
    final d = kMinBrushDiameter + t * (kMaxBrushDiameter - kMinBrushDiameter);
    controller.selectDiameter(d.roundToDouble());
  }

  @override
  Widget build(BuildContext context) {
    final d = controller.selectedDiameter
        .clamp(kMinBrushDiameter, kMaxBrushDiameter);
    final t = (d - kMinBrushDiameter) / (kMaxBrushDiameter - kMinBrushDiameter);
    final ink = controller.isEraser
        ? PictoPalette.outline
        : controller.selectedColor;
    final dotSize = _previewBox * d / kMaxBrushDiameter;

    return Row(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              return GestureDetector(
                key: const Key('pen_size_slider'),
                behavior: HitTestBehavior.opaque,
                onTapDown: (e) => _update(e.localPosition.dx, w),
                onHorizontalDragStart: (e) => _update(e.localPosition.dx, w),
                onHorizontalDragUpdate: (e) => _update(e.localPosition.dx, w),
                child: SizedBox(
                  height: 30,
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      Positioned(
                        left: _thumbWidth / 2,
                        right: _thumbWidth / 2,
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            color: PictoPalette.well,
                            border: Border.all(
                              color: PictoPalette.wellBorder,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: t * (w - _thumbWidth),
                        child: const SizedBox(
                          width: _thumbWidth,
                          height: 24,
                          child: RetroBevel(
                            outlineWidth: 2.0,
                            lightWidth: 1.6,
                            darkWidth: 1.6,
                            child: SizedBox.expand(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(width: 8),
        SizedBox.square(
          dimension: _previewBox,
          child: Center(
            child: Container(
              key: const Key('pen_size_preview'),
              width: math.max(2, dotSize),
              height: math.max(2, dotSize),
              decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
            ),
          ),
        ),
      ],
    );
  }
}
