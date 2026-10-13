import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// Bottom-tab scaffold around the tab branches defined in `app/router.dart`.
/// Tabs and labels match RN `app/(tabs)/_layout.tsx`; the custom look
/// (RN `BottomNav`) is a Day 5 task. Icons follow RN `TabItem`: outline when
/// idle, filled when selected (RN uses the Ionicons equivalents).
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        // Tapping the current tab again pops it back to its root.
        onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: const [
          NavigationDestination(
            icon: Icon(PhosphorIconsRegular.globe),
            selectedIcon: Icon(PhosphorIconsFill.globe),
            label: 'Circles',
          ),
          NavigationDestination(
            icon: Icon(PhosphorIconsRegular.soccerBall),
            selectedIcon: Icon(PhosphorIconsFill.soccerBall),
            label: 'Sports',
          ),
          NavigationDestination(
            icon: Icon(PhosphorIconsRegular.microphone),
            selectedIcon: Icon(PhosphorIconsFill.microphone),
            label: 'Collab',
          ),
          NavigationDestination(
            icon: Icon(PhosphorIconsRegular.user),
            selectedIcon: Icon(PhosphorIconsFill.user),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
