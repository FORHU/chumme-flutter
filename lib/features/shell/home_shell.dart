import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../ds/widgets/widgets.dart';

/// Bottom-tab scaffold around the tab branches defined in `app/router.dart`.
/// Tabs and labels match RN `app/(tabs)/_layout.tsx`; the bar itself is
/// [ChummeBottomNav] (RN `BottomNav`). Icons follow RN `TabItem`: outline when
/// idle, filled when selected (RN uses the Ionicons equivalents).
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _tabs = [
    ChummeBottomNavItem(
      icon: PhosphorIconsRegular.globe,
      selectedIcon: PhosphorIconsFill.globe,
      label: 'Circles',
    ),
    ChummeBottomNavItem(
      icon: PhosphorIconsRegular.soccerBall,
      selectedIcon: PhosphorIconsFill.soccerBall,
      label: 'Sports',
    ),
    ChummeBottomNavItem(
      icon: PhosphorIconsRegular.microphone,
      selectedIcon: PhosphorIconsFill.microphone,
      label: 'Collab',
    ),
    ChummeBottomNavItem(
      icon: PhosphorIconsRegular.user,
      selectedIcon: PhosphorIconsFill.user,
      label: 'Profile',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: ChummeBottomNav(
        items: _tabs,
        currentIndex: shell.currentIndex,
        // Tapping the current tab again pops it back to its root.
        onSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
      ),
    );
  }
}
