import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_quickstart/widgets/drawing_canvas.dart';

void main() {
  group('DrawingCanvasController redo, eyedropper, and undoable clear', () {
    const canvasSize = Size(360, 640);

    test('undo and redo restore strokes, and new stroke clears redo stack', () {
      final c = DrawingCanvasController();
      expect(c.canUndo, isFalse);
      expect(c.canRedo, isFalse);

      c.startStroke(const Offset(100, 100), canvasSize);
      c.appendPoint(const Offset(150, 150), canvasSize);
      c.endStroke();

      expect(c.hasContent, isTrue);
      expect(c.canUndo, isTrue);
      expect(c.canRedo, isFalse);

      c.undo();
      expect(c.hasContent, isFalse);
      expect(c.canRedo, isTrue);

      c.redo();
      expect(c.hasContent, isTrue);
      expect(c.canRedo, isFalse);

      // Undoing then starting a new stroke clears the redo stack.
      c.undo();
      expect(c.canRedo, isTrue);
      c.startStroke(const Offset(200, 200), canvasSize);
      c.endStroke();
      expect(c.canRedo, isFalse);
    });

    test('clearUndoable clears canvas and can be undone and redone', () {
      final c = DrawingCanvasController();
      c.startStroke(const Offset(80, 80), canvasSize);
      c.endStroke();
      expect(c.hasContent, isTrue);

      c.clearUndoable();
      expect(c.hasContent, isFalse);
      expect(c.canUndo, isTrue);

      c.undo();
      expect(c.hasContent, isTrue);

      c.redo();
      expect(c.hasContent, isFalse);
    });

    test('eyedropper samples ink color or paper without drawing', () {
      final c = DrawingCanvasController();
      // Paint a red dot (index 2 in kSketchInkPalette).
      c.selectColor(kSketchInkPalette[2]);
      c.selectDiameter(12.0);
      c.startStroke(const Offset(100, 100), canvasSize);
      c.endStroke();

      // Switch to blue, then arm eyedropper and tap the red dot.
      c.selectColor(kSketchInkPalette[8]);
      expect(c.selectedColor, kSketchInkPalette[8]);

      c.setEyedropper(true);
      expect(c.isEyedropper, isTrue);
      final strokeCountBefore = c.strokeCount;

      c.startStroke(const Offset(100, 100), canvasSize);
      c.endStroke();

      expect(c.isEyedropper, isFalse);
      expect(c.selectedColor, kSketchInkPalette[2]);
      expect(c.strokeCount, strokeCountBefore);

      // Arm eyedropper and tap blank paper -> selects eraser.
      c.setEyedropper(true);
      c.startStroke(const Offset(300, 500), canvasSize);
      c.endStroke();
      expect(c.isEyedropper, isFalse);
      expect(c.isEraser, isTrue);

      // selectPen() restores the last ink color (red).
      c.selectPen();
      expect(c.isEraser, isFalse);
      expect(c.selectedColor, kSketchInkPalette[2]);
    });
  });
}
