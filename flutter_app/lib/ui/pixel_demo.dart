import 'dart:async';

import 'package:flutter/widgets.dart';

import '../widgets/drawing_canvas.dart';
import 'pixel_box.dart';
import 'pixel_burger.dart';
import 'pixel_motion.dart';
import 'pixel_slide.dart';
import 'pixel_theme.dart';

/// Playground for the pixel UI kit: burger menu, four slide directions,
/// a pixel page route, and live tuning of steps/duration.
///
/// Run with: `flutter run -t lib/main_pixel_demo.dart`
class PixelDemoScreen extends StatefulWidget {
  const PixelDemoScreen({super.key});

  @override
  State<PixelDemoScreen> createState() => _PixelDemoScreenState();
}

class _PixelDemoScreenState extends State<PixelDemoScreen> {
  bool _menuOpen = false;
  bool _paletteOpen = false;
  bool _chatOpen = false;
  bool _toastOpen = false;
  int _steps = PixelMotion.steps;
  int _durationMs = PixelMotion.duration.inMilliseconds;
  Timer? _toastTimer;
  String _toastText = 'Sketch sent to 3 peers';
  final DrawingCanvasController _canvas = DrawingCanvasController();

  Duration get _duration => Duration(milliseconds: _durationMs);

  @override
  void dispose() {
    _toastTimer?.cancel();
    _canvas.dispose();
    super.dispose();
  }

  void _closeAll() => setState(() {
        _menuOpen = false;
        _paletteOpen = false;
        _chatOpen = false;
      });

  void _showToast([String text = 'Sketch sent to 3 peers']) {
    _toastTimer?.cancel();
    setState(() {
      _toastText = text;
      _toastOpen = true;
    });
    _toastTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _toastOpen = false);
    });
  }

  void _pushPage(PixelEdge from) {
    Navigator.of(context).push(
      PixelSlideRoute<void>(
        from: from,
        steps: _steps,
        duration: _duration,
        builder: (context) => _DemoPage(from: from),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    final size = MediaQuery.sizeOf(context);
    // Chrome goes on the short sides so the canvas gets the long axis.
    final landscape = size.width > size.height;
    final gap = SizedBox.square(dimension: px(3));

    final burger = PixelBurgerButton(
      key: const Key('demo_burger'),
      open: _menuOpen,
      duration: _duration,
      onPressed: () => setState(() => _menuOpen = !_menuOpen),
    );

    List<Widget> triggers() => <Widget>[
          PixelPaletteButton(
            controller: _canvas,
            onPressed: () => setState(() => _paletteOpen = true),
          ),
          PixelButton(
            key: const Key('demo_undo'),
            onPressed: _canvas.canUndo ? _canvas.undo : null,
            child: const Text('UNDO'),
          ),
          PixelButton(
            key: const Key('demo_clear'),
            onPressed:
                _canvas.hasContent || _canvas.canUndo ? _canvas.clear : null,
            child: const Text('CLEAR'),
          ),
          PixelButton(
            key: const Key('demo_open_chat'),
            onPressed: () => setState(() => _chatOpen = true),
            child: const Text('CHAT'),
          ),
        ];

    final Widget leadingBar = landscape
        ? Padding(
            padding: EdgeInsets.all(px(3)),
            child: Column(children: [burger]),
          )
        : Padding(
            padding: EdgeInsets.all(px(3)),
            child: Row(
              children: [
                burger,
                gap,
                const Expanded(
                  child: Text('Pixel UI kit', style: PixelText.title),
                ),
                Text(
                  'unit ${px.unit.toStringAsFixed(3)}',
                  style: PixelText.caption,
                ),
              ],
            ),
          );

    // Rebuilds with the canvas so UNDO/CLEAR enable as you draw.
    final Widget trailingBar = ListenableBuilder(
      listenable: _canvas,
      builder: (context, _) => Padding(
        padding: EdgeInsets.all(px(3)),
        child: landscape
            ? IntrinsicWidth(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final t in triggers()) ...[t, gap],
                  ],
                ),
              )
            : Wrap(
                spacing: px(3),
                runSpacing: px(3),
                alignment: WrapAlignment.center,
                children: triggers(),
              ),
      ),
    );

    final stage = Stack(
      children: [
        // Edge-to-edge canvas: long side fills the area, rotates with device.
        Positioned.fill(
          child: DrawingCanvas(
            controller: _canvas,
            adaptiveOrientation: true,
            showToolbar: false,
            fullBleed: true,
            showDrawHereGuide: true,
          ),
        ),

        // Left: burger menu with motion tuning.
        PixelSlidePanel(
          key: const Key('demo_menu_panel'),
          open: _menuOpen,
          edge: PixelEdge.left,
          extent: (landscape ? size.width * 0.4 : size.width * 0.72),
          steps: _steps,
          duration: _duration,
          onDismiss: _closeAll,
          child: PixelBox(
            cornerSteps: 0,
            shadow: 3,
            padding: const EdgeInsets.all(6),
            child: SingleChildScrollView(
              child: _MenuContent(
                steps: _steps,
                durationMs: _durationMs,
                onSteps: (v) => setState(() => _steps = v.clamp(1, 60)),
                onDuration: (v) =>
                    setState(() => _durationMs = v.clamp(0, 1000)),
                onNavigate: (edge) {
                  setState(() => _menuOpen = false);
                  _pushPage(edge);
                },
                onToast: () {
                  setState(() => _menuOpen = false);
                  _showToast();
                },
              ),
            ),
          ),
        ),

        // Palette: bottom in portrait, right in landscape (more room).
        PixelSlidePanel(
          key: const Key('demo_palette_panel'),
          open: _paletteOpen,
          edge: landscape ? PixelEdge.right : PixelEdge.bottom,
          extent: landscape ? size.width * 0.42 : null,
          steps: _steps,
          duration: _duration,
          onDismiss: _closeAll,
          child: PixelBox(
            cornerSteps: landscape ? 0 : 2,
            shadow: 0,
            padding: const EdgeInsets.all(8),
            child: SingleChildScrollView(
              child: PixelPaletteContent(
                controller: _canvas,
                onTextTool: () {
                  setState(() => _paletteOpen = false);
                  _showToast('Text tool: coming soon');
                },
              ),
            ),
          ),
        ),

        // Right: chat thread.
        PixelSlidePanel(
          key: const Key('demo_chat_panel'),
          open: _chatOpen,
          edge: PixelEdge.right,
          extent: landscape ? size.width * 0.45 : size.width * 0.85,
          steps: _steps,
          duration: _duration,
          onDismiss: _closeAll,
          child: PixelBox(
            cornerSteps: 0,
            padding: const EdgeInsets.all(6),
            child: _ChatContent(
              onClose: () => setState(() => _chatOpen = false),
            ),
          ),
        ),

        // Top: toast, no scrim, auto-hides.
        PixelSlidePanel(
          key: const Key('demo_toast_panel'),
          open: _toastOpen,
          edge: PixelEdge.top,
          scrim: false,
          steps: _steps,
          duration: _duration,
          child: Padding(
            padding: EdgeInsets.all(px(3)),
            child: PixelBox(
              color: PixelPalette.ink,
              borderColor: PixelPalette.ink,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                _toastText,
                key: const Key('demo_toast_text'),
                style: const TextStyle(
                  fontFamily: PixelText.family,
                  color: PixelPalette.paper,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ),
      ],
    );

    return ColoredBox(
      color: PixelPalette.surface,
      child: SafeArea(
        child: Flex(
          direction: landscape ? Axis.horizontal : Axis.vertical,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            leadingBar,
            Expanded(child: stage),
            trailingBar,
          ],
        ),
      ),
    );
  }
}

class _MenuContent extends StatelessWidget {
  final int steps;
  final int durationMs;
  final ValueChanged<int> onSteps;
  final ValueChanged<int> onDuration;
  final ValueChanged<PixelEdge> onNavigate;
  final VoidCallback onToast;

  const _MenuContent({
    required this.steps,
    required this.durationMs,
    required this.onSteps,
    required this.onDuration,
    required this.onNavigate,
    required this.onToast,
  });

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    final gap = SizedBox(height: px(4));

    Widget stepper(String label, String value, VoidCallback dec,
            VoidCallback inc, String keyPrefix) =>
        Row(
          children: [
            Expanded(child: Text(label, style: PixelText.label)),
            PixelButton(
              key: Key('${keyPrefix}_dec'),
              onPressed: dec,
              child: const Text('-'),
            ),
            SizedBox(
              width: px(36),
              child: Text(value,
                  textAlign: TextAlign.center, style: PixelText.body),
            ),
            PixelButton(
              key: Key('${keyPrefix}_inc'),
              onPressed: inc,
              child: const Text('+'),
            ),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('MENU', style: PixelText.title),
        gap,
        for (final (label, edge) in [
          ('Inbox', PixelEdge.right),
          ('Contacts', PixelEdge.right),
          ('Settings', PixelEdge.bottom),
        ]) ...[
          PixelButton(
            key: Key('demo_menu_${label.toLowerCase()}'),
            onPressed: () => onNavigate(edge),
            child: Text(label.toUpperCase()),
          ),
          SizedBox(height: px(3)),
        ],
        PixelButton(
          key: const Key('demo_toast'),
          onPressed: onToast,
          child: const Text('TOAST DEMO'),
        ),
        gap,
        const Text('MOTION TUNING', style: PixelText.caption),
        SizedBox(height: px(2)),
        stepper('Steps', '$steps', () => onSteps(steps - 1),
            () => onSteps(steps + 1), 'demo_steps'),
        SizedBox(height: px(3)),
        stepper('ms', '$durationMs', () => onDuration(durationMs - 40),
            () => onDuration(durationMs + 40), 'demo_ms'),
        SizedBox(height: px(2)),
        Text(
          '≈ ${durationMs == 0 ? '-' : (steps * 1000 / durationMs).round()} fps',
          style: PixelText.caption,
        ),
      ],
    );
  }
}

/// Slide-out palette: every ink, brush sizes, eraser, and optional text tool.
/// Selected options render "pressed" into their shadow.
class PixelPaletteContent extends StatelessWidget {
  final DrawingCanvasController controller;
  final VoidCallback? onTextTool;

  const PixelPaletteContent({
    super.key,
    required this.controller,
    this.onTextTool,
  });

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final selectedArgb =
            controller.isEraser ? null : controller.selectedColor.toARGB32();
        final inkForDots =
            controller.isEraser ? PixelPalette.muted : controller.selectedColor;

        Widget toggle({
          required Key key,
          required bool selected,
          required VoidCallback onTap,
          required Widget child,
          EdgeInsets padding = const EdgeInsets.all(3),
        }) =>
            Semantics(
              button: true,
              selected: selected,
              child: GestureDetector(
                key: key,
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: PixelBox(
                  pressed: selected,
                  color: selected ? PixelPalette.surface : PixelPalette.panel,
                  padding: padding,
                  child: child,
                ),
              ),
            );

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('PALETTE', style: PixelText.title),
            SizedBox(height: px(4)),
            Wrap(
              spacing: px(3),
              runSpacing: px(3),
              children: [
                for (var i = 0; i < kSketchInkPalette.length; i++)
                  Semantics(
                    button: true,
                    selected: kSketchInkPalette[i].toARGB32() == selectedArgb,
                    child: GestureDetector(
                      key: Key('demo_ink_$i'),
                      onTap: () => controller.selectColor(kSketchInkPalette[i]),
                      child: PixelBox(
                        pressed:
                            kSketchInkPalette[i].toARGB32() == selectedArgb,
                        color: kSketchInkPalette[i],
                        borderColor:
                            kSketchInkPalette[i].toARGB32() == selectedArgb
                                ? PixelPalette.accent
                                : PixelPalette.outline,
                        border: kSketchInkPalette[i].toARGB32() == selectedArgb
                            ? 2
                            : 1,
                        padding: EdgeInsets.zero,
                        child: SizedBox.square(dimension: px(20)),
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(height: px(5)),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, brush) in kBrushSizes.indexed) ...[
                  toggle(
                    key: Key('demo_brush_$i'),
                    selected: controller.selectedDiameter == brush.diameter,
                    onTap: () => controller.selectDiameter(brush.diameter),
                    child: SizedBox.square(
                      dimension: px(14),
                      child: Center(
                        child: SizedBox.square(
                          dimension: px(brush.diameter),
                          child: ColoredBox(color: inkForDots),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: px(3)),
                ],
                toggle(
                  key: const Key('demo_eraser'),
                  selected: controller.isEraser,
                  onTap: controller.selectEraser,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                  child: SizedBox(
                    height: px(14),
                    child: const Center(
                      child: Text('ERASE', style: PixelText.label),
                    ),
                  ),
                ),
                if (onTextTool != null) ...[
                  const Spacer(),
                  // Big roman T: text tool placeholder.
                  Semantics(
                    button: true,
                    label: 'Text tool',
                    child: GestureDetector(
                      key: const Key('demo_text_tool'),
                      behavior: HitTestBehavior.opaque,
                      onTap: onTextTool,
                      child: PixelBox(
                        padding: EdgeInsets.zero,
                        child: SizedBox.square(
                          dimension: px(30),
                          child: const Center(
                            child: Text(
                              'T',
                              style: TextStyle(
                                fontFamily: 'serif',
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                                color: PixelPalette.ink,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            SizedBox(height: px(4)),
          ],
        );
      },
    );
  }
}

/// Bar button that opens the palette and previews the active ink.
class PixelPaletteButton extends StatelessWidget {
  final DrawingCanvasController controller;
  final VoidCallback onPressed;

  const PixelPaletteButton({
    super.key,
    required this.controller,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => PixelButton(
        key: const Key('demo_open_palette'),
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PixelBox(
              color: controller.isEraser
                  ? PixelPalette.paper
                  : controller.selectedColor,
              shadow: 0,
              cornerSteps: 0,
              padding: EdgeInsets.zero,
              child: SizedBox.square(dimension: px(8)),
            ),
            SizedBox(width: px(3)),
            Text(controller.isEraser ? 'ERASE' : 'PALETTE'),
          ],
        ),
      ),
    );
  }
}

class _ChatContent extends StatelessWidget {
  final VoidCallback onClose;

  const _ChatContent({required this.onClose});

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            PixelButton(
              key: const Key('demo_chat_close'),
              onPressed: onClose,
              child: const Text('>'),
            ),
            SizedBox(width: px(4)),
            const Text('person1', style: PixelText.title),
          ],
        ),
        SizedBox(height: px(6)),
        for (final (mine, text) in [
          (false, 'yo'),
          (true, 'sent you a sketch'),
          (false, 'nice'),
        ]) ...[
          Align(
            alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
            child: PixelBox(
              color: mine ? PixelPalette.accent : PixelPalette.surface,
              shadow: 1,
              child: Text(
                text,
                style: PixelText.body.copyWith(
                  color: mine ? PixelPalette.paper : null,
                ),
              ),
            ),
          ),
          SizedBox(height: px(4)),
        ],
      ],
    );
  }
}

class _DemoPage extends StatelessWidget {
  final PixelEdge from;

  const _DemoPage({required this.from});

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    return ColoredBox(
      color: PixelPalette.paper,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(px(6)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PixelButton(
                key: const Key('demo_page_back'),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('< BACK'),
              ),
              SizedBox(height: px(8)),
              Text('Page from ${from.name}', style: PixelText.title),
              SizedBox(height: px(4)),
              const Text(
                'PixelSlideRoute: stepped + grid-snapped push/pop.',
                style: PixelText.body,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
