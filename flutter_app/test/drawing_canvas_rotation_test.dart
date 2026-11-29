import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_quickstart/drawing_model.dart';
import 'package:flutter_quickstart/main_pixel_demo.dart';
import 'package:flutter_quickstart/widgets/drawing_canvas.dart';

/// Draws a stroke from canvas-fraction [a] to [b] on a [size] surface.
void drawStroke(
  DrawingCanvasController c,
  Offset a,
  Offset b, {
  Size size = const Size(360, 640),
}) {
  c.startStroke(Offset(a.dx * size.width, a.dy * size.height), size);
  c.appendPoint(Offset(b.dx * size.width, b.dy * size.height), size);
  c.endStroke();
}

void main() {
  group('DrawingCanvasController orientation', () {
    test('portrait -> landscape -> portrait is lossless', () {
      final c = DrawingCanvasController();
      addTearDown(c.dispose);
      drawStroke(c, const Offset(0.1, 0.1), const Offset(0.6, 0.3));
      final before = Uint8List.fromList(c.pixels);

      c.setLandscape(true);
      expect(c.width, kBitmapHeight);
      expect(c.height, kBitmapWidth);
      expect(c.isLandscape, isTrue);
      expect(c.pixels.where((p) => p != 0).length,
          before.where((p) => p != 0).length);

      c.setLandscape(false);
      expect(c.width, kBitmapWidth);
      expect(c.pixels, before);
    });

    test('rotates content counter-clockwise into landscape', () {
      final c = DrawingCanvasController();
      addTearDown(c.dispose);
      // Mark near the portrait top-left corner.
      c.startStroke(const Offset(2.5, 2.5), const Size(360, 640));
      c.endStroke();
      expect(c.pixels[2 * kBitmapWidth + 2], isNot(0));

      c.setLandscape(true);
      // Portrait (x, y) -> landscape (y, W-1-x): top-left -> bottom-left.
      final w = c.width;
      expect(c.pixels[(kBitmapWidth - 1 - 2) * w + 2], isNot(0));
      expect(c.pixels[2 * w + 2], 0);
    });

    test('undo history follows the rotation', () {
      final c = DrawingCanvasController();
      addTearDown(c.dispose);
      drawStroke(c, const Offset(0.2, 0.2), const Offset(0.8, 0.2));
      c.setLandscape(true);
      drawStroke(
        c,
        const Offset(0.2, 0.8),
        const Offset(0.8, 0.8),
        size: const Size(640, 360),
      );
      expect(c.strokeCount, 2);

      c.undo();
      expect(c.strokeCount, 1);
      expect(c.hasContent, isTrue);
      c.undo();
      expect(c.hasContent, isFalse);
    });

    test('payload carries landscape dimensions', () {
      final c = DrawingCanvasController();
      addTearDown(c.dispose);
      c.setLandscape(true);
      drawStroke(c, const Offset(0.1, 0.5), const Offset(0.9, 0.5),
          size: const Size(640, 360));
      final payload = c.toPayload();
      expect(payload.width, kBitmapHeight);
      expect(payload.height, kBitmapWidth);
      final parsed = DrawingPayload.tryParse(payload.toJson())!;
      expect(parsed.pixels, payload.pixels);
    });
  });

  group('Pixel demo canvas', () {
    testWidgets('fills the long axis and flips to landscape on rotate',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      // Tall enough for the bar to wrap: the test font is much wider than
      // the device's, so bar buttons take two rows here.
      tester.view.physicalSize = const Size(400, 1000);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const PixelDemoApp());
      await tester.pumpAndSettle();
      final surface = find.byKey(const Key('sketch_canvas_surface'));
      final portrait = tester.getSize(surface);
      expect(portrait.width, closeTo(400, 0.5)); // edge to edge
      expect(portrait.height, greaterThan(portrait.width));

      await tester.drag(surface, const Offset(80, 40));
      await tester.pump();

      tester.view.physicalSize = const Size(1000, 400);
      await tester.pumpAndSettle();
      final landscape = tester.getSize(surface);
      expect(landscape.width, greaterThan(landscape.height));
      expect(landscape.height, closeTo(400, 0.5)); // edge to edge
      expect(
          tester
              .widget<DrawingCanvas>(find.byType(DrawingCanvas))
              .controller
              .hasContent,
          isTrue);
    });
  });

  group('Draw-here guide', () {
    testWidgets('shows at canvas-pixel scale and vanishes on first touch',
        (tester) async {
      final c = DrawingCanvasController();
      addTearDown(c.dispose);
      // 720x1280 surface = exactly 2 screen px per canvas px.
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(720, 1280);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 720,
            height: 1280,
            child: DrawingCanvas(
              controller: c,
              showToolbar: false,
              fullBleed: true,
              showDrawHereGuide: true,
            ),
          ),
        ),
      ));
      final guide = find.byKey(const Key('draw_here_guide'));
      expect(guide, findsOneWidget);
      expect(tester.getSize(guide),
          const Size(kDrawHereGuideWidth * 2.0, kDrawHereGuideHeight * 2.0));
      expect(tester.getCenter(guide),
          tester.getCenter(find.byType(DrawingCanvas)));

      final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('sketch_canvas_surface'))));
      await tester.pump();
      expect(guide, findsNothing);
      await gesture.up();
      await tester.pump();

      // Stays gone even after clearing.
      c.clear();
      await tester.pump();
      expect(guide, findsNothing);
    });
  });
}
