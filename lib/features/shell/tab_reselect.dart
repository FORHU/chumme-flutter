import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ds/tokens.dart';

/// The tab the user tapped again while already on its root page, by the
/// tab's root path. [count] makes two taps in a row two changes.
typedef TabReselected = ({String tab, int count});

final tabReselectProvider = NotifierProvider<TabReselect, TabReselected?>(TabReselect.new);

class TabReselect extends Notifier<TabReselected?> {
  @override
  TabReselected? build() => null;

  void reselect(String tab) => state = (tab: tab, count: (state?.count ?? 0) + 1);
}

/// Scrolls [child]'s list back to the top when its tab is tapped again, as
/// a native tab bar does. The list is [controller], or else whichever scroll
/// view below uses the page's [PrimaryScrollController] (any vertical list
/// that doesn't bring its own controller).
class ScrollToTopOnReselect extends ConsumerWidget {
  const ScrollToTopOnReselect({super.key, required this.tab, this.controller, required this.child});

  final String tab;
  final ScrollController? controller;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(tabReselectProvider, (_, next) {
      if (next?.tab != tab) return;
      final scroll = controller ?? PrimaryScrollController.maybeOf(context);
      if (scroll == null) return;
      for (final position in scroll.positions) {
        position.animateTo(0, duration: ChummeMotion.state, curve: Curves.easeOutCubic);
      }
    });
    return child;
  }
}
