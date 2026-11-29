import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';
import 'drawing_canvas.dart';

const int kMaxCanvasTextLength = 64;

Future<void> promptAndAddCanvasText(
  BuildContext context,
  DrawingCanvasController controller,
) async {
  final text = await showCanvasTextDialog(context);
  if (text != null) controller.addText(text);
}

/// Returns null on cancel. ASCII only, since that's all the font has.
Future<String?> showCanvasTextDialog(
  BuildContext context, {
  String initial = '',
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _CanvasTextDialog(initial: initial),
    );

class _CanvasTextDialog extends StatefulWidget {
  final String initial;

  const _CanvasTextDialog({required this.initial});

  @override
  State<_CanvasTextDialog> createState() => _CanvasTextDialogState();
}

class _CanvasTextDialogState extends State<_CanvasTextDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text);

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    return Material(
      type: MaterialType.transparency,
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(px(6)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: PixelBox(
              shadow: 3,
              padding: const EdgeInsets.all(6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.initial.isEmpty ? 'ADD TEXT' : 'EDIT TEXT',
                    style: PixelText.title,
                  ),
                  SizedBox(height: px(4)),
                  PixelBox(
                    shadow: 0,
                    color: PixelPalette.paper,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: TextField(
                      key: const Key('canvas_text_field'),
                      controller: _controller,
                      autofocus: true,
                      minLines: 1,
                      maxLines: 3,
                      maxLength: kMaxCanvasTextLength,
                      style: PixelText.body,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'[\x20-\x7E\n]'),
                        ),
                      ],
                      decoration: const InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        counterText: '',
                        hintText: 'Say something',
                      ),
                    ),
                  ),
                  SizedBox(height: px(2)),
                  const Text(
                    'Drag it around. Pinch to resize, twist to turn.',
                    style: PixelText.caption,
                  ),
                  SizedBox(height: px(4)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      PixelButton(
                        key: const Key('canvas_text_cancel_button'),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('CANCEL'),
                      ),
                      SizedBox(width: px(3)),
                      PixelButton(
                        key: const Key('canvas_text_ok_button'),
                        color: PixelPalette.accent,
                        onPressed: _submit,
                        child: Text(
                          widget.initial.isEmpty ? 'ADD' : 'SAVE',
                          style: PixelText.label.copyWith(
                            color: PixelPalette.paper,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
