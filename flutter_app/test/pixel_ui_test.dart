import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_quickstart/main_pixel_demo.dart';
import 'package:flutter_quickstart/ui/pixel_burger.dart';
import 'package:flutter_quickstart/ui/pixel_motion.dart';
import 'package:flutter_quickstart/ui/pixel_slide.dart';
import 'package:flutter_quickstart/ui/pixel_theme.dart';

void main() {
  group('SteppedCurve', () {
    test('quantizes into discrete frames with exact endpoints', () {
      const curve = SteppedCurve(4);
      expect(curve.transform(0), 0);
      expect(curve.transform(0.1), 0);
      expect(curve.transform(0.3), 0.25);
      expect(curve.transform(0.6), 0.5);
      expect(curve.transform(0.99), 0.75);
      expect(curve.transform(1), 1);
    });
  });

  group('PixelScale', () {
    test('matches canvas grid and snaps to whole physical pixels', () {
      // Pixel 9a: 1080px wide at dpr 2.625 -> 3 physical px per art pixel.
      final px = PixelScale.fromMetrics(
        logicalWidth: 1080 / 2.625,
        devicePixelRatio: 2.625,
      );
      expect(px.unit * 2.625, closeTo(3, 1e-9));
      expect(px.snap(px.unit * 2.4), closeTo(px.unit * 2, 1e-9));

      // Tiny screens never go below one physical pixel.
      final tiny = PixelScale.fromMetrics(
        logicalWidth: 200,
        devicePixelRatio: 1,
      );
      expect(tiny.unit, 1);
    });
  });

  group('Burger sprite', () {
    test('frames run from three bars to an X', () {
      expect(kBurgerFrames.first.length, 27); // 3 bars x 9 cells
      expect(kBurgerFrames.first.toSet().length, 27);
      final x = kBurgerFrames.last.toSet();
      expect(x, containsAll([(1, 1), (9, 9), (1, 9), (9, 1), (5, 5)]));
      expect(burgerFrameFor(0), 0);
      expect(burgerFrameFor(1), kBurgerFrames.length - 1);
    });
  });

  group('PixelSlidePanel', () {
    Widget host({required bool open, VoidCallback? onDismiss}) =>
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(400, 800)),
            child: Stack(
              children: [
                PixelSlidePanel(
                  open: open,
                  edge: PixelEdge.left,
                  extent: 200,
                  onDismiss: onDismiss,
                  child: const SizedBox.expand(child: Text('panel body')),
                ),
              ],
            ),
          ),
        );

    testWidgets('slides in stepped frames and dismisses via scrim',
        (tester) async {
      var dismissed = false;
      await tester.pumpWidget(host(open: false));
      expect(find.text('panel body').hitTestable(), findsNothing);

      await tester
          .pumpWidget(host(open: true, onDismiss: () => dismissed = true));
      await tester.pump(const Duration(milliseconds: 120));
      final render = tester.renderObject<RenderPixelSlide>(
        find.byType(PixelSlide),
      );
      // Mid-animation: partly hidden, on whole art-pixel offsets.
      expect(render.delta.dx, lessThan(0));
      expect(render.delta.dx, greaterThan(-200));

      await tester.pumpAndSettle();
      expect(render.delta, Offset.zero);
      expect(find.text('panel body').hitTestable(), findsOneWidget);

      await tester.tapAt(const Offset(350, 400));
      expect(dismissed, isTrue);
    });
  });

  group('Demo app', () {
    testWidgets('burger opens menu; page route pushes and pops',
        (tester) async {
      await tester.pumpWidget(const PixelDemoApp());

      expect(find.text('MENU').hitTestable(), findsNothing);
      await tester.tap(find.byKey(const Key('demo_burger')));
      await tester.pumpAndSettle();
      expect(find.text('MENU').hitTestable(), findsOneWidget);

      await tester.tap(find.byKey(const Key('demo_menu_inbox')));
      await tester.pumpAndSettle();
      expect(find.text('Page from right'), findsOneWidget);

      await tester.tap(find.byKey(const Key('demo_page_back')));
      await tester.pumpAndSettle();
      expect(find.text('Page from right'), findsNothing);
    });

    testWidgets('palette slide-out picks ink, eraser, and text tool',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 900);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const PixelDemoApp());

      expect(find.text('PALETTE').hitTestable(), findsOneWidget); // bar button
      await tester.tap(find.byKey(const Key('demo_open_palette')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('demo_ink_9')).hitTestable(), findsOneWidget);
      expect(
          find.byKey(const Key('demo_brush_2')).hitTestable(), findsOneWidget);

      await tester.tap(find.byKey(const Key('demo_eraser')));
      await tester.pump();
      // Bar button reflects the eraser.
      expect(find.text('ERASE'), findsNWidgets(2));

      await tester.tap(find.byKey(const Key('demo_ink_2')));
      await tester.pump();
      expect(find.text('ERASE'), findsOneWidget);

      await tester.tap(find.byKey(const Key('demo_text_tool')));
      await tester.pumpAndSettle();
      expect(find.text('Text tool: coming soon'), findsOneWidget);
      expect(find.byKey(const Key('demo_ink_9')).hitTestable(), findsNothing);

      // Let the toast timer finish.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });
  });
}
