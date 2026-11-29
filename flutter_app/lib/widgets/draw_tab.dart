import 'package:flutter/widgets.dart';

import '../active_unicast_store.dart';
import '../address_book_store.dart';
import '../messenger_session.dart';
import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';
import 'drawing_canvas.dart';
import 'drawing_preview.dart';
import 'recipient_selector.dart';

/// Pixel-styled Draw tab: recipient picker, send button, active unicast banner,
/// and bitmap drawing canvas.
class DrawTab extends StatelessWidget {
  final MessengerSession session;
  final DrawingCanvasController canvasController;
  final ContactEntry? selectedRecipient;
  final bool isSending;
  final ValueChanged<ContactEntry?> onRecipientChanged;
  final VoidCallback onSend;
  final void Function(String text) showSnack;

  const DrawTab({
    super.key,
    required this.session,
    required this.canvasController,
    required this.selectedRecipient,
    required this.isSending,
    required this.onRecipientChanged,
    required this.onSend,
    required this.showSnack,
  });

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    final activeRecipient = selectedRecipient;
    final activeUnicast = session.activeUnicast;

    return Padding(
      padding: EdgeInsets.fromLTRB(px(4), px(2), px(4), px(4)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: RecipientSelector(
                  selectedRecipient: activeRecipient,
                  contacts: session.contacts,
                  nearbyPeerCount: session.nearbyPeers.length,
                  maxHops: session.meshConfig.maxHops,
                  isDevCloudEnabled: session.includeCloudPeersForDev,
                  hasActiveUnicast: activeUnicast != null,
                  onChanged: onRecipientChanged,
                ),
              ),
              SizedBox(width: px(3)),
              _SendButton(
                canvasController: canvasController,
                isSending: isSending,
                isDirect: activeRecipient != null,
                hasActiveUnicast: activeUnicast != null,
                onSend: onSend,
              ),
            ],
          ),
          if (activeRecipient == null && activeUnicast != null) ...[
            SizedBox(height: px(3)),
            _ActiveUnicastBanner(
              activeUnicast: activeUnicast,
              onLoadIntoCanvas: () {
                final payload = activeUnicast.drawingPayload;
                if (payload == null) return;
                canvasController.loadPayload(payload);
                showSnack('Loaded active unicast onto canvas');
              },
              onClear: () async {
                await session.clearActiveUnicast();
                if (!context.mounted) return;
                showSnack('Cleared active unicast');
              },
            ),
          ],
          SizedBox(height: px(3)),
          Expanded(
            child: DrawingCanvas(controller: canvasController),
          ),
        ],
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  final DrawingCanvasController canvasController;
  final bool isSending;
  final bool isDirect;
  final bool hasActiveUnicast;
  final VoidCallback onSend;

  const _SendButton({
    required this.canvasController,
    required this.isSending,
    required this.isDirect,
    required this.hasActiveUnicast,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: canvasController,
      builder: (context, _) {
        final canSend = canvasController.hasContent && !isSending;
        final buttonLabel = isSending
            ? 'Sending'
            : isDirect
                ? 'Send'
                : hasActiveUnicast
                    ? 'Replace'
                    : 'Send';
        return PixelButton(
          key: const Key('send_sketch_button'),
          color: isDirect ? PixelPalette.success : PixelPalette.accent,
          onPressed: canSend ? onSend : null,
          child: Text(
            buttonLabel,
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
  final VoidCallback onLoadIntoCanvas;
  final VoidCallback onClear;

  const _ActiveUnicastBanner({
    required this.activeUnicast,
    required this.onLoadIntoCanvas,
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
            onPressed: onLoadIntoCanvas,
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
