import 'package:flutter/material.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';

import '../pixel_theme.dart';
import '../retro_bevel.dart';
import '../retro_window.dart';

/// What a button does, which sets its face color.
enum RetroTone {
  neutral(PictoPalette.face, PictoPalette.bevelLight, PictoPalette.bevelDark,
      PictoPalette.outline),
  primary(PictoPalette.titleBar, Color(0xFF3FA3B8), Color(0xFF00404F),
      PictoPalette.white),
  success(PictoPalette.success, Color(0xFF4CC79F), Color(0xFF03513A),
      PictoPalette.white),
  danger(PictoPalette.danger, Color(0xFFF47A93), Color(0xFF8E1031),
      PictoPalette.white);

  final Color face;
  final Color light;
  final Color dark;
  final Color label;

  const RetroTone(this.face, this.light, this.dark, this.label);
}

/// Small labelled retro button (the viewer's REPLY proportions).
class RetroTextButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool selected;
  final RetroTone tone;
  final double height;

  const RetroTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.tone = RetroTone.neutral,
    this.height = 36,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: RetroButton(
        outlineWidth: 2.2,
        lightWidth: 2.0,
        darkWidth: 2.0,
        selected: selected,
        faceColor: tone.face,
        lightColor: tone.light,
        darkColor: tone.dark,
        onPressed: onPressed,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: PictoText.smallButton.copyWith(color: tone.label),
        ),
      ),
    );
  }
}

/// Small filled label pill (E2EE / NEARBY / hop badges).
class RetroTag extends StatelessWidget {
  final String label;
  final Color color;

  const RetroTag({
    super.key,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        border: Border.all(color: PictoPalette.outline, width: 1.5),
      ),
      child: Text(label, style: PictoText.tag),
    );
  }
}

/// Sunken-well text field in the retro style.
class RetroField extends StatelessWidget {
  final TextEditingController? controller;
  final String? hintText;
  final int? maxLength;
  final bool autofocus;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  const RetroField({
    super.key,
    this.controller,
    this.hintText,
    this.maxLength,
    this.autofocus = false,
    this.textInputAction,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: PictoPalette.well,
        border: Border.all(color: PictoPalette.wellBorder, width: 2),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: controller,
          autofocus: autofocus,
          maxLength: maxLength,
          textInputAction: textInputAction,
          onSubmitted: onSubmitted,
          style: PictoText.body,
          cursorColor: PictoPalette.outline,
          decoration: InputDecoration(
            isDense: true,
            border: InputBorder.none,
            counterText: '',
            hintText: hintText,
            hintStyle: PictoText.caption,
          ),
        ),
      ),
    );
  }
}

/// Retro-framed modal dialog: a centered [RetroWindow] with a close button.
Future<T?> showRetroDialog<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: PictoPalette.outline.withValues(alpha: 0.45),
    transitionDuration: Duration.zero,
    pageBuilder: (dialogContext, _, __) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: RetroWindow(
              title: title,
              closeKey: const Key('retro_dialog_close'),
              onClose: () => Navigator.of(dialogContext).pop(),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Builder(builder: builder),
              ),
            ),
          ),
        ),
      );
    },
  );
}
