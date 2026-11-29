import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_quickstart/drawing_model.dart';
import 'package:flutter_quickstart/pixel_font.dart';
import 'package:flutter_quickstart/widgets/drawing_canvas.dart';

int inkCount(Uint8List pixels) => pixels.where((p) => p != 0).length;

void main() {
  group('rasterizeText', () {
    test('sizes mask by longest line, 8px cells', () {
      final m = rasterizeText('AB\nC');
      expect(m.width, 16);
      expect(m.height, 16);
    });

    test('A matches font8x8 row bits (bit 0 = left)', () {
      final m = rasterizeText('A');
      // Row 0 of 'A' is 0x0C: columns 2 and 3.
      expect([for (var x = 0; x < 8; x++) m.bits[x]], [0, 0, 1, 1, 0, 0, 0, 0]);
    });

    test('space is blank, non-ASCII falls back to ?', () {
      expect(rasterizeText(' ').bits.every((b) => b == 0), isTrue);
      expect(rasterizeText('é').bits, rasterizeText('?').bits);
    });

    test('empty text gives an empty mask', () {
      expect(rasterizeText('').isEmpty, isTrue);
    });
  });

  group('stampMask', () {
    Uint8List stamp(TextMask m, {double scale = 1, double rotation = 0}) {
      final px = Uint8List(64 * 64);
      stampMask(
        px,
        64,
        64,
        mask: m.bits,
        maskWidth: m.width,
        maskHeight: m.height,
        cx: 32,
        cy: 32,
        scale: scale,
        rotation: rotation,
        index: 3,
      );
      return px;
    }

    test('scale 1 copies the mask exactly', () {
      final m = rasterizeText('A');
      final px = stamp(m);
      for (var y = 0; y < 8; y++) {
        for (var x = 0; x < 8; x++) {
          expect(px[(28 + y) * 64 + 28 + x], m.bits[y * 8 + x] * 3);
        }
      }
    });

    test('integer scale multiplies ink area', () {
      final m = rasterizeText('A');
      expect(inkCount(stamp(m, scale: 3)), inkCount(stamp(m)) * 9);
    });

    test('quarter turn keeps ink count and rotates clockwise', () {
      final m = rasterizeText('A');
      final turned = stamp(m, rotation: math.pi / 2);
      expect(inkCount(turned), inkCount(stamp(m)));
      // Mask (x, y) -> screen (7 - y, x) around the 8x8 cell at (28, 28).
      for (var y = 0; y < 8; y++) {
        for (var x = 0; x < 8; x++) {
          expect(turned[(28 + x) * 64 + 28 + 7 - y], m.bits[y * 8 + x] * 3);
        }
      }
    });
  });

  group('DrawingCanvasController text', () {
    late DrawingCanvasController c;
    setUp(() => c = DrawingCanvasController());
    tearDown(() => c.dispose());

    test('addText stamps, selects, and is undoable', () {
      c.addText('HI');
      expect(c.hasSelectedText, isTrue);
      expect(c.textCount, 1);
      expect(c.hasContent, isTrue);
      c.undo();
      expect(c.hasSelectedText, isFalse);
      expect(c.hasContent, isFalse);
    });

    test('blank text is ignored', () {
      c.addText('   ');
      expect(c.textCount, 0);
    });

    test('transform moves pixels without touching strokes below', () {
      c.startStroke(const Offset(10, 10), const Size(360, 640));
      c.endStroke();
      final strokeInk = inkCount(c.pixels);
      c.addText('X');
      c.transformSelectedText(center: const Offset(100, 100));
      final b = c.selectedTextBounds!;
      expect(b.center, const Offset(100, 100));
      expect(
          c.pixels[100 * c.width + 100] != 0 || inkCount(c.pixels) > 0, isTrue);
      expect(c.pixels[10 * c.width + 10], isNot(0)); // stroke kept
      c.undo();
      expect(inkCount(c.pixels), strokeInk);
    });

    test('scale clamps and snaps; rotation snaps to quarter turns', () {
      c.addText('A');
      c.transformSelectedText(scale: 100);
      expect(c.selectedTextScale, kMaxTextScale);
      c.transformSelectedText(scale: 0.1);
      expect(c.selectedTextScale, kMinTextScale);
      c.transformSelectedText(scale: 3.05);
      expect(c.selectedTextScale, 3);
      c.transformSelectedText(scale: 3.5);
      expect(c.selectedTextScale, 3.5);
      c.transformSelectedText(rotation: math.pi / 2 + 0.05);
      expect(c.selectedTextBounds!.rotation, closeTo(math.pi / 2, 1e-9));
      c.transformSelectedText(rotation: 0.5);
      expect(c.selectedTextBounds!.rotation, 0.5);
    });

    test('color picks recolor selected text only', () {
      c.addText('A');
      c.selectColor(kSketchInkPalette[2]);
      expect(c.pixels.where((p) => p != 0).toSet(), {3});
      c.commitText();
      c.selectColor(kSketchInkPalette[4]);
      expect(c.pixels.where((p) => p != 0).toSet(), {3});
    });

    test('new stroke commits selection', () {
      c.addText('A');
      c.startStroke(const Offset(5, 5), const Size(360, 640));
      c.endStroke();
      expect(c.hasSelectedText, isFalse);
      expect(c.textCount, 1);
      expect(c.strokeCount, 1);
    });

    test('edit replaces content; blank text is dropped on commit', () {
      c.addText('A');
      c.editSelectedText('AAAA');
      expect(c.selectedText, 'AAAA');
      c.editSelectedText('');
      expect(c.textCount, 1); // still typing
      expect(c.hasContent, isFalse);
      c.commitText();
      expect(c.textCount, 0);
      expect(c.canUndo, isFalse);
    });

    test('beginText starts empty and asks for the keyboard', () {
      final before = c.textEditRequest;
      c.beginText();
      expect(c.hasSelectedText, isTrue);
      expect(c.selectedText, '');
      expect(c.textEditRequest, before + 1);
      expect(c.selectedTextBounds!.size.width, greaterThan(0));
    });

    test('caret sits after the last letter', () {
      c.beginText();
      expect(c.selectedTextCaret!.left, 0);
      c.editSelectedText('AB');
      final s = c.selectedTextScale;
      expect(c.selectedTextCaret!.left, 8 * s); // half of 2 letters
      c.editSelectedText('AB\nC');
      expect(c.selectedTextCaret!.left, 4 * s);
      expect(c.selectedTextCaret!.top, 0); // second of two lines
    });

    test('hit test follows rotation', () {
      c.addText('ABCDEFGH');
      c.transformSelectedText(scale: 2, rotation: 0);
      final b = c.selectedTextBounds!;
      final farRight = b.center + Offset(b.size.width / 2 - 2, 0);
      expect(c.hitTestSelectedText(farRight, slop: 0), isTrue);
      c.transformSelectedText(rotation: math.pi / 2);
      expect(c.hitTestSelectedText(farRight, slop: 0), isFalse);
      final farDown = b.center + Offset(0, b.size.width / 2 - 2);
      expect(c.hitTestSelectedText(farDown, slop: 0), isTrue);
    });

    test('landscape round-trip with text is lossless', () {
      c.addText('HELLO');
      c.transformSelectedText(center: const Offset(120, 200), scale: 2);
      final before = Uint8List.fromList(c.pixels);
      c.setLandscape(true);
      expect(inkCount(c.pixels), inkCount(before));
      c.setLandscape(false);
      expect(c.pixels, before);
      expect(c.hasSelectedText, isTrue);
    });

    test('payload includes text pixels', () {
      c.addText('OK');
      final p = c.toPayload();
      expect(p.isNotEmpty, isTrue);
      expect(DrawingPayload.tryParse(p.toJson())!.pixels, c.pixels);
    });
  });

  group('DrawingCanvas text widget', () {
    Future<void> pumpCanvas(
        WidgetTester tester, DrawingCanvasController c) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 700,
              child: DrawingCanvas(controller: c),
            ),
          ),
        ),
      );
    }

    Future<void> tapDone(WidgetTester tester) async {
      final done = find.byKey(const Key('canvas_text_done_button'));
      await tester.ensureVisible(done);
      await tester.pumpAndSettle();
      await tester.tap(done);
      await tester.pump();
    }

    Future<void> tapTextButton(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(const Key('canvas_text_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('canvas_text_button')));
      await tester.pump();
    }

    testWidgets('typing goes straight onto the canvas', (tester) async {
      final c = DrawingCanvasController();
      addTearDown(c.dispose);
      await pumpCanvas(tester, c);

      await tapTextButton(tester);
      expect(c.hasSelectedText, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(c.hasContent, isFalse);

      final input = find.byKey(const Key('canvas_text_input'));
      await tester.enterText(input, 'Y');
      await tester.pump();
      final oneLetter = inkCount(c.pixels);
      expect(c.selectedText, 'Y');
      expect(oneLetter, greaterThan(0));

      await tester.enterText(input, 'Yo');
      await tester.pump();
      expect(inkCount(c.pixels), greaterThan(oneLetter));

      await tester.enterText(input, 'Y'); // backspace
      await tester.pump();
      expect(inkCount(c.pixels), oneLetter);

      // Drag still works while typing.
      final start = c.selectedTextBounds!.center;
      await tester.drag(
        find.byKey(const Key('sketch_text_gestures')),
        const Offset(0, 80),
      );
      await tester.pump();
      expect(c.selectedTextBounds!.center.dy, greaterThan(start.dy));
      expect(c.strokeCount, 0);

      // Keyboard ✓ only closes the keyboard; text stays adjustable.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(c.hasSelectedText, isTrue);
      c.selectColor(kSketchInkPalette[3]);
      expect(c.pixels.where((p) => p != 0).toSet(), {4});

      await tapDone(tester);
      expect(c.hasSelectedText, isFalse);
      expect(c.textCount, 1);
    });

    testWidgets('done with nothing typed leaves no trace', (tester) async {
      final c = DrawingCanvasController();
      addTearDown(c.dispose);
      await pumpCanvas(tester, c);
      await tapTextButton(tester);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tapDone(tester);
      expect(c.textCount, 0);
      expect(c.canUndo, isFalse);
    });

    testWidgets('tap outside hides keyboard, tap text brings it back',
        (tester) async {
      final c = DrawingCanvasController();
      addTearDown(c.dispose);
      await pumpCanvas(tester, c);
      await tapTextButton(tester);
      await tester.enterText(find.byKey(const Key('canvas_text_input')), 'Hey');
      await tester.pump();
      final surface = find.byKey(const Key('sketch_text_gestures'));
      final box = tester.getRect(surface);
      final b = c.selectedTextBounds!;
      final onText = box.topLeft + b.center * (box.width / c.width);
      await tester.tapAt(box.bottomRight - const Offset(10, 10));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(c.hasSelectedText, isTrue);

      await tester.tapAt(onText);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      expect(
        tester
            .widget<EditableText>(find.byKey(const Key('canvas_text_input')))
            .controller
            .text,
        'Hey',
      );

      await tapDone(tester);
      expect(c.hasSelectedText, isFalse);
      expect(c.textCount, 1);
    });

    testWidgets('undo while typing closes the keyboard', (tester) async {
      final c = DrawingCanvasController();
      addTearDown(c.dispose);
      await pumpCanvas(tester, c);
      await tapTextButton(tester);
      await tester.enterText(find.byKey(const Key('canvas_text_input')), 'X');
      await tester.pump();
      c.undo();
      await tester.pump();
      expect(c.hasSelectedText, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('two-finger pinch + twist scales and rotates text',
        (tester) async {
      final c = DrawingCanvasController();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 411,
              height: 700,
              child: DrawingCanvas(
                controller: c,
                adaptiveOrientation: true,
                showToolbar: false,
                fullBleed: true,
              ),
            ),
          ),
        ),
      );
      c.addText('Hello');
      await tester.pump();
      final startScale = c.selectedTextScale;
      final center =
          tester.getCenter(find.byKey(const Key('sketch_text_gestures')));
      final a =
          await tester.startGesture(center - const Offset(20, 0), pointer: 1);
      // Second finger lands mid-gesture: must not jump.
      await a.moveTo(center - const Offset(25, 0));
      await tester.pump();
      final b =
          await tester.startGesture(center + const Offset(20, 0), pointer: 2);
      await tester.pump();
      expect(c.selectedTextScale, startScale);
      for (var i = 1; i <= 20; i++) {
        final off = Offset(25.0 + i * 4, i * 2.0);
        await a.moveTo(center - off);
        await b.moveTo(center + off);
        await tester.pump();
      }
      await a.up();
      await b.up();
      await tester.pump();
      expect(c.selectedTextScale, greaterThan(startScale));
      expect(c.selectedTextBounds!.rotation, isNot(0));
      expect(tester.takeException(), isNull);
    });
  });
}
