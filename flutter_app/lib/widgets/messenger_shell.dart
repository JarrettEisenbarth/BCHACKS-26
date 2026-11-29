import 'dart:async';

import 'package:flutter/material.dart';

import '../messenger_scope.dart';
import '../ui/pixel_box.dart';
import '../ui/pixel_theme.dart';
import 'draw_tab.dart';
import 'inbox_tab.dart';
import 'mesh_tab.dart';

/// Pixel-styled three-tab shell (Draw, Inbox, Mesh) backed by [MessengerScope].
class MeshMessengerShell extends StatefulWidget {
  const MeshMessengerShell({super.key});

  @override
  State<MeshMessengerShell> createState() => _MeshMessengerShellState();
}

class _MeshMessengerShellState extends State<MeshMessengerShell> {
  int _selectedTab = 0;
  StreamSubscription<({String text, Duration duration})>? _noticeSub;
  MessengerController? _boundCtrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ctrl = MessengerScope.read(context);
    if (_boundCtrl != ctrl) {
      _noticeSub?.cancel();
      _boundCtrl = ctrl;
      _noticeSub = ctrl.notices.listen((n) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              backgroundColor: PixelPalette.ink,
              content: Text(
                n.text,
                style: PixelText.body.copyWith(color: PixelPalette.paper),
              ),
              duration: n.duration,
            ),
          );
      });
    }
  }

  @override
  void dispose() {
    _noticeSub?.cancel();
    super.dispose();
  }

  void _selectTab(int index) {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    setState(() => _selectedTab = index);
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MessengerScope.of(context);
    final session = ctrl.session;
    final px = PixelScale.of(context);

    return Scaffold(
      backgroundColor: PixelPalette.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(px(4), px(3), px(4), px(2)),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('MESH SKETCH', style: PixelText.title),
                  ),
                  _SyncStatusPill(isActive: session.isSyncActive),
                ],
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _selectedTab,
                children: [
                  const DrawTab(),
                  InboxTab(
                    isActiveTab: _selectedTab == 1,
                    onReply: (_) => _selectTab(0),
                  ),
                  MeshTab(onCompose: (_) => _selectTab(0)),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(px(4), px(2), px(4), px(3)),
          child: Row(
            children: [
              Expanded(
                child: _PixelTabButton(
                  label: 'Draw',
                  selected: _selectedTab == 0,
                  onTap: () => _selectTab(0),
                ),
              ),
              SizedBox(width: px(2)),
              Expanded(
                child: _PixelTabButton(
                  label: 'Inbox',
                  badgeKey: const Key('inbox_unread_badge'),
                  badgeCount: ctrl.unreadCount,
                  badgeColor: PixelPalette.accent,
                  selected: _selectedTab == 1,
                  onTap: () => _selectTab(1),
                ),
              ),
              SizedBox(width: px(2)),
              Expanded(
                child: _PixelTabButton(
                  label: 'Mesh',
                  badgeCount: session.nearbyPeers.length,
                  badgeColor: PixelPalette.success,
                  selected: _selectedTab == 2,
                  onTap: () => _selectTab(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PixelTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final int badgeCount;
  final Color badgeColor;
  final Key? badgeKey;
  final VoidCallback onTap;

  const _PixelTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
    this.badgeColor = PixelPalette.accent,
    this.badgeKey,
  });

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: PixelBox(
        pressed: selected,
        color: selected ? PixelPalette.ink : PixelPalette.panel,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: PixelText.label.copyWith(
                color: selected ? PixelPalette.paper : PixelPalette.ink,
              ),
            ),
            if (badgeCount > 0) ...[
              SizedBox(width: px(2)),
              PixelBox(
                key: badgeKey,
                shadow: 0,
                cornerSteps: 0,
                color: badgeColor,
                borderColor: badgeColor,
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  '$badgeCount',
                  style: PixelText.caption.copyWith(
                    color: PixelPalette.paper,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ] else if (badgeKey != null)
              SizedBox.shrink(key: badgeKey),
          ],
        ),
      ),
    );
  }
}

class _SyncStatusPill extends StatelessWidget {
  final bool isActive;

  const _SyncStatusPill({required this.isActive});

  @override
  Widget build(BuildContext context) {
    final px = PixelScale.of(context);
    final color = isActive ? PixelPalette.success : PixelPalette.warning;
    return PixelBox(
      shadow: 0,
      borderColor: color,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ColoredBox(
            color: color,
            child: SizedBox.square(dimension: px(5)),
          ),
          SizedBox(width: px(2)),
          Text(
            isActive ? 'SYNCING' : 'PAUSED',
            style: PixelText.caption.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
