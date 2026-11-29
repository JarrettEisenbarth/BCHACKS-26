import 'package:flutter/widgets.dart';

import '../../messenger_scope.dart';
import '../retro_window.dart';
import 'settings_sections.dart';

/// Retro-windowed settings screen: device, radio, address book, nearby peers,
/// and motion tuning, each in a minimizable [RetroWindow].
class PictoSettingsScreen extends StatefulWidget {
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
  State<PictoSettingsScreen> createState() => _PictoSettingsScreenState();
}

class _PictoSettingsScreenState extends State<PictoSettingsScreen> {
  final Set<String> _minimized = <String>{};

  void _toggleMinimized(String id) {
    setState(() {
      if (!_minimized.add(id)) {
        _minimized.remove(id);
      }
    });
  }

  Widget _window(String id, String title, Widget body, {int badgeCount = 0}) {
    return RetroWindow(
      key: Key('settings_window_$id'),
      title: title,
      badgeCount: badgeCount,
      minimized: _minimized.contains(id),
      minimizeKey: Key('settings_min_$id'),
      onMinimize: () => _toggleMinimized(id),
      child: Padding(padding: const EdgeInsets.all(10), child: body),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final session = ctrl.session;
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;

    final device = _window('device', 'This device', const DeviceSection());
    final radio = _window('radio', 'Radio', const RadioSection());
    final contacts = _window(
      'contacts',
      'Address book',
      ContactsSection(onComposeToDraw: widget.onComposeToDraw),
      badgeCount: session.contacts.length,
    );
    final nearby = _window(
      'nearby',
      'Nearby',
      const NearbySection(),
      badgeCount: session.nearbyPeers.length,
    );
    final motion = _window(
      'motion',
      'Motion',
      MotionSection(
        steps: widget.steps,
        durationMs: widget.durationMs,
        onDecSteps: widget.onDecSteps,
        onIncSteps: widget.onIncSteps,
        onDecDuration: widget.onDecDuration,
        onIncDuration: widget.onIncDuration,
      ),
    );

    const gap = SizedBox(height: 10);

    final Widget content;
    if (landscape) {
      content = SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [device, gap, radio, gap, motion],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [contacts, gap, nearby],
              ),
            ),
          ],
        ),
      );
    } else {
      content = ListView(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        children: [device, gap, radio, gap, contacts, gap, nearby, gap, motion],
      );
    }

    if (landscape) {
      return Padding(
        padding: const EdgeInsets.only(right: 12, top: 8, bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: content),
            const SizedBox(width: 8),
            widget.bottomMenu,
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: content),
        Padding(
          padding: const EdgeInsets.fromLTRB(36, 4, 36, 10),
          child: widget.bottomMenu,
        ),
      ],
    );
  }
}
