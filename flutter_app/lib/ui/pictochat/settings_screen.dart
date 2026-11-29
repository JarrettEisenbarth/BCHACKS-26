import 'package:flutter/material.dart';

import '../../widgets/address_book_tab.dart';
import '../../widgets/mesh_tab.dart';
import '../pixel_box.dart';
import '../pixel_theme.dart';

/// Settings screen (Figma `settings` frame is empty): preserves the existing
/// device, sync, contacts, nearby peers, and motion-tuning cards on the
/// Pictochat background with the shared bottom menu.
class PictoSettingsScreen extends StatelessWidget {
  final int steps;
  final int durationMs;
  final VoidCallback onDecSteps;
  final VoidCallback onIncSteps;
  final VoidCallback onDecDuration;
  final VoidCallback onIncDuration;
  final VoidCallback onComposeToDraw;
  final Widget bottomMenu;

  const PictoSettingsScreen({
    super.key,
    required this.steps,
    required this.durationMs,
    required this.onDecSteps,
    required this.onIncSteps,
    required this.onDecDuration,
    required this.onIncDuration,
    required this.onComposeToDraw,
    required this.bottomMenu,
  });

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;

    Widget stepRow(
      String label,
      String val,
      VoidCallback dec,
      VoidCallback inc,
    ) =>
        Row(
          children: [
            Expanded(child: Text(label, style: PixelText.label)),
            PixelButton(onPressed: dec, child: const Text('-')),
            SizedBox(
              width: px(32),
              child: Text(val, textAlign: TextAlign.center),
            ),
            PixelButton(onPressed: inc, child: const Text('+')),
          ],
        );

    final list = Material(
      color: Colors.transparent,
      child: ListView(
        padding: EdgeInsets.fromLTRB(px(4), px(4), px(4), px(8)),
        children: [
          const ThisDeviceCard(),
          SizedBox(height: px(4)),
          const SyncSettingsCard(),
          SizedBox(height: px(4)),
          AddressBookCard(onCompose: (_) => onComposeToDraw()),
          SizedBox(height: px(4)),
          const NearbyPeersCard(),
          SizedBox(height: px(4)),
          PixelBox(
            padding: const EdgeInsets.all(6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('MOTION TUNING', style: PixelText.caption),
                SizedBox(height: px(2)),
                stepRow('Steps', '$steps', onDecSteps, onIncSteps),
                SizedBox(height: px(2)),
                stepRow('ms', '$durationMs', onDecDuration, onIncDuration),
              ],
            ),
          ),
        ],
      ),
    );

    if (landscape) {
      return Padding(
        padding: const EdgeInsets.only(right: 12, top: 8, bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: list),
            const SizedBox(width: 8),
            bottomMenu,
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: list),
        Padding(
          padding: const EdgeInsets.fromLTRB(36, 4, 36, 10),
          child: bottomMenu,
        ),
      ],
    );
  }
}
