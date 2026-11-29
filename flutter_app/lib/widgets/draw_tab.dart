import 'package:flutter/widgets.dart';

import '../active_unicast_store.dart';
import '../messenger_scope.dart';
import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';
import 'drawing_canvas.dart';
import 'drawing_preview.dart';
import 'recipient_selector.dart';

/// Pixel-styled Draw tab: recipient picker, send button, active unicast banner,
/// and bitmap drawing canvas, driven by [MessengerScope].
class DrawTab extends StatelessWidget {
  const DrawTab({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final px = PixelScale.of(context);
    final activeRecipient = ctrl.selectedRecipient;
    final activeUnicast = ctrl.session.activeUnicast;

    return Padding(
      padding: EdgeInsets.fromLTRB(px(4), px(2), px(4), px(4)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: RecipientSelector()),
              SizedBox(width: px(3)),
              _SendButton(
                ctrl: ctrl,
                isDirect: activeRecipient != null,
                hasActiveUnicast: activeUnicast != null,
              ),
            ],
          ),
          if (activeRecipient == null && activeUnicast != null) ...[
            SizedBox(height: px(3)),
            _ActiveUnicastBanner(
              activeUnicast: activeUnicast,
              onEdit: ctrl.loadActiveUnicastOntoCanvas,
              onClear: ctrl.clearActiveUnicast,
            ),
          ],
          SizedBox(height: px(3)),
          Expanded(child: DrawingCanvas(controller: ctrl.canvas)),
        ],
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  final MessengerController ctrl;
  final bool isDirect;
  final bool hasActiveUnicast;

  const _SendButton({
    required this.ctrl,
    required this.isDirect,
    required this.hasActiveUnicast,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl.canvas,
      builder: (context, _) {
        final canSend = ctrl.canvas.hasContent && !ctrl.isSending;
        final label = ctrl.isSending
            ? 'Sending'
            : (isDirect ? 'Send' : (hasActiveUnicast ? 'Replace' : 'Send'));
        return PixelButton(
          key: const Key('send_sketch_button'),
          color: isDirect ? PixelPalette.success : PixelPalette.accent,
          onPressed: canSend ? ctrl.sendSketch : null,
          child: Text(
            label,
            style: PixelText.label.copyWith(
              color: canSend ? PixelPalette.paper : PixelPalette.muted,
            ),
          ),
        );
      },
    );
  }
}

class _ActiveUnicastBanner extends StatelessWidget {
  final ActiveUnicast activeUnicast;
  final VoidCallback onEdit;
  final VoidCallback onClear;

  const _ActiveUnicastBanner({
    required this.activeUnicast,
    required this.onEdit,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    final delivered = activeUnicast.deliveredCount;
    final peerNoun = delivered == 1 ? 'peer' : 'peers';
    final statusText = delivered == 0
        ? 'Waiting for new peers in mesh range'
        : 'Sent to $delivered $peerNoun · auto-broadcasts';

    return PixelBox(
      key: const Key('active_unicast_banner'),
      shadow: 1,
      borderColor: PixelPalette.accent,
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          SizedBox(
            width: 38,
            height: 38,
            child: DrawingPreview(rawDrawing: activeUnicast.drawing),
          ),
          SizedBox(width: px(3)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ACTIVE MAIN UNICAST',
                  style: PixelText.label.copyWith(color: PixelPalette.accent),
                ),
                Text(
                  statusText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PixelText.caption,
                ),
              ],
            ),
          ),
          SizedBox(width: px(2)),
          PixelButton(
            key: const Key('edit_active_unicast_button'),
            onPressed: onEdit,
            child: const Text('EDIT'),
          ),
          SizedBox(width: px(2)),
          PixelButton(
            key: const Key('clear_active_unicast_button'),
            color: PixelPalette.danger,
            onPressed: onClear,
            child: Text(
              'X',
              style: PixelText.label.copyWith(color: PixelPalette.paper),
            ),
          ),
        ],
      ),
    );
  }
}
