import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Bottom-tab scaffold around the tab branches defined in `app/router.dart`.
/// Tabs and labels match RN `app/(tabs)/_layout.tsx`; the custom look
/// (RN `BottomNav`) is a Day 5 task. Icons are Material placeholders until the
/// icon set is decided on Day 3.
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
          NavigationDestination(icon: Icon(Icons.bubble_chart_outlined), label: 'Circles'),
          NavigationDestination(icon: Icon(Icons.sports_soccer_outlined), label: 'Sports'),
          NavigationDestination(icon: Icon(Icons.mic_none_outlined), label: 'Collab'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }
}
