import 'package:flutter/material.dart';

import '../active_unicast_store.dart';
import '../address_book_store.dart';
import '../messenger_session.dart';
import 'drawing_canvas.dart';
import 'drawing_preview.dart';
import 'recipient_selector.dart';

/// Draw tab: recipient picker, send button, active unicast banner, and canvas.
///
/// Stateless: canvas controller, selection, and sending state are owned by
/// the shell so they survive tab switches.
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
    final activeRecipient = selectedRecipient;
    final activeUnicast = session.activeUnicast;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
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
              const SizedBox(width: 8),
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
            const SizedBox(height: 8),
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
          const SizedBox(height: 10),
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
        final canSend = canvasController.hasStrokes && !isSending;
        final buttonLabel = isSending
            ? 'Sending'
            : isDirect
                ? 'Send'
                : hasActiveUnicast
                    ? 'Replace'
                    : 'Send';
        return SizedBox(
          height: 40,
          child: FilledButton.icon(
            key: const Key('send_sketch_button'),
            onPressed: canSend ? onSend : null,
            style: FilledButton.styleFrom(
              backgroundColor:
                  isDirect ? const Color(0xFF059669) : const Color(0xFF1D4ED8),
              disabledBackgroundColor: const Color(0xFFCBD5E1),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: isSending
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    isDirect
                        ? Icons.lock_rounded
                        : hasActiveUnicast
                            ? Icons.published_with_changes_rounded
                            : Icons.wifi_tethering_rounded,
                    size: 16,
                  ),
            label: Text(
              buttonLabel,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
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
    final delivered = activeUnicast.deliveredCount;
    final peerNoun = delivered == 1 ? 'peer' : 'peers';
    final statusText = delivered == 0
        ? 'Waiting for new peers in mesh range'
        : 'Sent to $delivered $peerNoun · auto-broadcasts to new peers';

    return Material(
      key: const Key('active_unicast_banner'),
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: const Color(0xFF1D4ED8).withValues(alpha: 0.30),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: DrawingPreview(
                rawDrawing: activeUnicast.drawing,
                borderRadius: 8,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Active main unicast',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1D4ED8),
                    ),
                  ),
                  Text(
                    statusText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF475569),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              key: const Key('edit_active_unicast_button'),
              tooltip: 'Load onto canvas to edit',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              onPressed: onLoadIntoCanvas,
              icon: const Icon(
                Icons.edit_outlined,
                size: 18,
                color: Color(0xFF1D4ED8),
              ),
            ),
            IconButton(
              key: const Key('clear_active_unicast_button'),
              tooltip: 'Stop broadcasting unicast',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              onPressed: onClear,
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: Color(0xFFE11D48),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
