import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_quickstart/message.dart';
import 'package:flutter_quickstart/messenger_scope.dart';
import 'package:flutter_quickstart/ui/pictochat/message_viewer.dart';
import 'package:flutter_quickstart/ui/pixel_app.dart';
import 'package:flutter_quickstart/ui/retro_bevel.dart';
import 'package:flutter_quickstart/user.dart';
import 'package:flutter_quickstart/widgets/drawing_canvas.dart';

import 'support/fake_messenger_session.dart';

Future<void> pumpZoomCanvas(
  WidgetTester tester,
  DrawingCanvasController controller,
) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(411, 700);
  addTearDown(tester.view.reset);
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 411,
          height: 700,
          child: DrawingCanvas(
            controller: controller,
            fullBleed: true,
          ),
        ),
      ),
    ),
  );
}

Future<({TestGesture a, TestGesture b})> pinchCanvas(
    WidgetTester tester) async {
  final center =
      tester.getCenter(find.byKey(const Key('sketch_canvas_surface')));
  final a = await tester.startGesture(
    center - const Offset(20, 0),
    pointer: 1,
  );
  await a.moveTo(center - const Offset(25, 0));
  await tester.pump();
  final b = await tester.startGesture(
    center + const Offset(20, 0),
    pointer: 2,
  );
  await tester.pump();
  for (var i = 1; i <= 12; i++) {
    final offset = Offset(25.0 + i * 8, 0);
    await a.moveTo(center - offset);
    await b.moveTo(center + offset);
    await tester.pump();
  }
  return (a: a, b: b);
}

void main() {
  test('controller zoom buttons clamp, snap, and report availability', () {
    final controller = DrawingCanvasController();
    addTearDown(controller.dispose);

    expect(controller.zoom, DrawingCanvasController.minZoom);
    expect(controller.canZoomOut, isFalse);
    controller.zoomIn();
    expect(controller.zoom, 1.5);
    expect(controller.canZoomOut, isTrue);

    for (var i = 0; i < 10; i++) {
      controller.zoomIn();
    }
    expect(controller.zoom, DrawingCanvasController.maxZoom);
    expect(controller.canZoomIn, isFalse);

    while (controller.canZoomOut) {
      controller.zoomOut();
    }
    expect(controller.zoom, DrawingCanvasController.minZoom);
    expect(controller.canZoomOut, isFalse);
  });

  testWidgets('two-finger pinch cancels the stroke and zooms the sheet',
      (tester) async {
    final controller = DrawingCanvasController();
    addTearDown(controller.dispose);
    await pumpZoomCanvas(tester, controller);
    await tester.pump();

    final pinch = await pinchCanvas(tester);
    await pinch.a.up();
    await pinch.b.up();
    await tester.pump();

    expect(controller.hasContent, isFalse);
    final transform = tester.widget<Transform>(
      find.byKey(const Key('sketch_zoom_transform')),
    );
    expect(transform.transform.getMaxScaleOnAxis(), greaterThan(1));
  });

  testWidgets('pinch blocks drawing until every finger lifts, then draws',
      (tester) async {
    final controller = DrawingCanvasController();
    addTearDown(controller.dispose);
    await pumpZoomCanvas(tester, controller);
    await tester.pump();

    final pinch = await pinchCanvas(tester);
    await pinch.b.up();
    await tester.pump();

    final center =
        tester.getCenter(find.byKey(const Key('sketch_canvas_surface')));
    final earlyDraw = await tester.startGesture(
      center + const Offset(0, 100),
      pointer: 3,
    );
    await earlyDraw.moveBy(const Offset(40, 20));
    await tester.pump();
    await earlyDraw.up();
    await pinch.a.up();
    await tester.pump();
    expect(controller.hasContent, isFalse);

    final draw = await tester.startGesture(
      center + const Offset(0, 100),
      pointer: 4,
    );
    await draw.moveBy(const Offset(40, 20));
    await tester.pump();
    await draw.up();
    await tester.pump();

    expect(controller.hasContent, isTrue);
  });

  testWidgets('button zoom keeps the viewport center fixed', (tester) async {
    final controller = DrawingCanvasController();
    addTearDown(controller.dispose);
    await pumpZoomCanvas(tester, controller);
    await tester.pump();

    controller.zoomIn();
    await tester.pump();

    final transform = tester.widget<Transform>(
      find.byKey(const Key('sketch_zoom_transform')),
    );
    expect(transform.transform.getMaxScaleOnAxis(), closeTo(1.5, 0.001));

    final center = tester.getCenter(
      find.byKey(const Key('sketch_zoom_transform')),
    );
    final draw = await tester.startGesture(center, pointer: 1);
    await draw.moveBy(const Offset(1, 1));
    await tester.pump();
    await draw.up();
    await tester.pump();

    final centerX = controller.width ~/ 2;
    final centerY = controller.height ~/ 2;
    var stampedCenter = false;
    for (var y = centerY - 2; y <= centerY + 2; y++) {
      for (var x = centerX - 2; x <= centerX + 2; x++) {
        stampedCenter |= controller.pixels[y * controller.width + x] != 0;
      }
    }
    expect(stampedCenter, isTrue);
  });

  testWidgets('draw screen zoom buttons control canvas zoom', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 900);
    addTearDown(tester.view.reset);

    final alice = await LocalUser.generate(name: 'Alice');
    final session = FakeMessengerSession(alice);
    addTearDown(session.disposeSession);
    await tester.pumpWidget(PixelApp(injectedSession: session));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home_draw')));
    await tester.pumpAndSettle();

    final zoomOut = find.byKey(const Key('tool_zoom_out'));
    expect(tester.widget<RetroButton>(zoomOut).onPressed, isNull);

    await tester.tap(find.byKey(const Key('tool_zoom_in')));
    await tester.pumpAndSettle();

    final controller =
        tester.widget<DrawingCanvas>(find.byType(DrawingCanvas)).controller;
    expect(controller.zoom, closeTo(1.5, 0.001));
    expect(tester.widget<RetroButton>(zoomOut).onPressed, isNotNull);
    final transform = tester.widget<Transform>(
      find.byKey(const Key('sketch_zoom_transform')),
    );
    expect(transform.transform.getMaxScaleOnAxis(), closeTo(1.5, 0.001));
  });

  testWidgets('message viewer wraps drawings in a zoomable viewer',
      (tester) async {
    final alice = await LocalUser.generate(name: 'Alice');
    final bob = await LocalUser.generate(name: 'Bob');
    final session = FakeMessengerSession(alice);
    addTearDown(session.disposeSession);
    final messenger = MessengerController(session);
    addTearDown(messenger.dispose);
    final message = Message.fromUsers(
      id: 'zoom-message',
      sender: bob.user,
      recipient: alice.user,
      drawing: sampleSketch(0.2, 0.2, 0.8, 0.8).toJson(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MessengerScope(
          controller: messenger,
          child: MessageViewerScreen(
            title: 'From @Bob',
            message: message,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('viewer_zoom')), findsOneWidget);
  });
}
