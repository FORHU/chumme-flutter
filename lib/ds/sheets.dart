import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Opens a Chumme bottom sheet. Every sheet in the app goes through this, so
/// they all look and fit the same:
///
/// - the drag handle, and the corners, colour and hairline from the theme's
///   `bottomSheetTheme`;
/// - kept below the status bar, and clear of the home indicator at the
///   bottom (the sheet's content needs no `SafeArea` of its own);
/// - lifted above the keyboard, so a form's fields and button stay in view
///   (the content needs no `viewInsets` padding of its own);
/// - at most [maxHeightFactor] of the screen tall, when given. Without it a
///   sheet is as tall as its content, up to just under the status bar.
///
/// Content that fills a bounded height (a list with `Expanded`) gets that
/// height from [maxHeightFactor].
Future<T?> showChummeSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double? maxHeightFactor,
}) => showModalBottomSheet<T>(
  context: context,
  showDragHandle: true,
  // Lets a tall sheet use the screen instead of stopping at Material's 9/16.
  isScrollControlled: true,
  useSafeArea: true,
  constraints: maxHeightFactor == null
      ? null
      : BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor),
  builder: (sheetContext) => ChummeSheetFrame(child: builder(sheetContext)),
);

/// The inside edge of a Chumme sheet: room for the keyboard and the home
/// indicator. [showChummeSheet] puts every sheet in one; public for tests and
/// for a sheet shown some other way.
class ChummeSheetFrame extends StatelessWidget {
  const ChummeSheetFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // The keyboard covers the home indicator, so whichever is taller, not
    // both: some platforms keep reporting the indicator with the keyboard up.
    final bottom = math.max(media.viewInsets.bottom, media.padding.bottom);
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      // Consumed here, so nothing inside pads for either a second time.
      child: MediaQuery(
        data: media.removeViewInsets(removeBottom: true).removePadding(removeBottom: true),
        child: child,
      ),
    );
  }
}
