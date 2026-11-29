import 'package:flutter/widgets.dart';

import '../../message.dart';
import '../../reaction.dart';
import '../pixel_icons.dart';
import '../pixel_theme.dart';
import '../retro_bevel.dart';

/// Shows the retro reaction strip near [anchor] and returns the tapped id.
Future<String?> showReactionPicker(
  BuildContext context, {
  required Rect anchor,
  required Set<String> selected,
}) {
  const pickerWidth = 210.0;
  const pickerHeight = 40.0;
  const margin = 8.0;
  final screen = MediaQuery.sizeOf(context);
  final maxLeft = (screen.width - pickerWidth - margin).clamp(
    margin,
    double.infinity,
  );
  final left = (anchor.center.dx - pickerWidth / 2).clamp(margin, maxLeft);
  final above = anchor.top - pickerHeight - margin;
  final below = anchor.bottom + margin;
  final maxTop = (screen.height - pickerHeight - margin).clamp(
    margin,
    double.infinity,
  );
  final top = (above >= margin ? above : below).clamp(margin, maxTop);

  return showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Reactions',
    barrierColor: PictoPalette.outline.withValues(alpha: 0.12),
    transitionDuration: Duration.zero,
    pageBuilder: (dialogContext, _, __) {
      return Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            child: SizedBox(
              width: pickerWidth,
              height: pickerHeight,
              child: RetroBevel(
                outlineWidth: 2.2,
                lightWidth: 1.8,
                darkWidth: 1.8,
                padding: const EdgeInsets.all(5),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final reaction in kReactions)
                      GestureDetector(
                        key: Key('reaction_option_${reaction.id}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () =>
                            Navigator.of(dialogContext).pop(reaction.id),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: selected.contains(reaction.id)
                                ? PictoPalette.well
                                : PictoPalette.face,
                            border: Border.all(
                              color: selected.contains(reaction.id)
                                  ? PictoPalette.outline
                                  : PictoPalette.wellBorder,
                              width: selected.contains(reaction.id) ? 3.0 : 2.0,
                            ),
                          ),
                          child: Center(
                            child: FigmaSvg(
                              reaction.asset,
                              width: 20,
                              height: 20,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Reaction chips shown beneath a sketch bubble.
class ReactionBar extends StatelessWidget {
  final Message message;
  final String localUserId;
  final ValueChanged<String> onToggle;

  const ReactionBar({
    super.key,
    required this.message,
    required this.localUserId,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final list in [message.senderReactions, message.recipientReactions]) {
      for (final id in list.toSet()) {
        if (reactionById(id) != null) {
          counts[id] = (counts[id] ?? 0) + 1;
        }
      }
    }
    if (counts.isEmpty) return const SizedBox.shrink();

    final mine = message.reactionsBy(localUserId).toSet();
    final messageId = message.id ?? 'unknown';
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final reaction in kReactions)
          if (counts.containsKey(reaction.id))
            GestureDetector(
              key: Key('reaction_chip_${messageId}_${reaction.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => onToggle(reaction.id),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                decoration: BoxDecoration(
                  color: mine.contains(reaction.id)
                      ? PictoPalette.well
                      : PictoPalette.face,
                  border: Border.all(
                    color: mine.contains(reaction.id)
                        ? PictoPalette.outline
                        : PictoPalette.wellBorder,
                    width: mine.contains(reaction.id) ? 3.0 : 2.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FigmaSvg(reaction.asset, width: 18, height: 18),
                    if ((counts[reaction.id] ?? 0) > 1)
                      Padding(
                        padding: const EdgeInsets.only(left: 3),
                        child: Text(
                          '${counts[reaction.id]}',
                          style: const TextStyle(
                            fontFamily: 'Minecraft',
                            fontSize: 10,
                            color: PictoPalette.outline,
                            height: 1,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
