import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../app/router.dart';
import '../../core/permissions/notification_permission.dart';
import '../../ds/widgets/widgets.dart';
import 'tab_reselect.dart';

/// Bottom-tab scaffold around the tab branches defined in `app/router.dart`.
/// Tabs and labels match RN `app/(tabs)/_layout.tsx`; the bar itself is
/// [ChummeBottomNav] (RN `BottomNav`). Icons follow RN `TabItem`: outline when
/// idle, filled when selected (RN uses the Ionicons equivalents).
///
/// Asks to show notifications the first time it opens, for users who
/// onboarded before onboarding asked (see [NotificationPermission]).
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({
    super.key,
    required this.shell,
    required this.location,
    this.navOverContent = false,
  });

  final StatefulNavigationShell shell;

  /// The current path, to tell a tab's root page from a page pushed on it.
  final String location;

  /// Each tab's root path, in [_tabs] order.
  static const tabRoots = [Routes.community, Routes.sports, Routes.collab, Routes.profile];

  /// The page runs under the tab bar, as every RN tab does, rather than
  /// stopping above it. Only the Circles globe asks for this: the map reaches
  /// the bottom edge and its overlays clear the bar through the body's
  /// MediaQuery padding. Other pages don't pad for the bar, so they keep it
  /// out of their layout.
  final bool navOverContent;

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
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  @override
  void initState() {
    super.initState();
    ref.read(notificationPermissionProvider).requestOnce();
  }

  /// Tapping the current tab again pops it back to its root, or, already
  /// there, scrolls its list to the top ([ScrollToTopOnReselect]).
  void _select(int i) {
    final shell = widget.shell;
    final root = HomeShell.tabRoots[i];
    if (i == shell.currentIndex && widget.location == root) {
      ref.read(tabReselectProvider.notifier).reselect(root);
      return;
    }
    shell.goBranch(i, initialLocation: i == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.shell;
    return Scaffold(
      extendBody: widget.navOverContent,
      body: shell,
      bottomNavigationBar: ChummeBottomNav(
        items: HomeShell._tabs,
        currentIndex: shell.currentIndex,
        onSelected: _select,
      ),
    );
  }
}
