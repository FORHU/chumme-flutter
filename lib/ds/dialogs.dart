import 'package:flutter/material.dart';

/// Every dialog in the app opens through one of these, so they share the
/// theme's `dialogTheme` (surface, corners, hairline, scrim). Use
/// [showChummeConfirm] to ask, [showChummeNotice] to tell, and
/// [showChummeDialog] for anything else (a menu, a picker).

/// Asks before doing something. True only when the person confirmed; tapping
/// outside or Cancel is false. [destructive] paints the confirm action in the
/// error colour (RN `ActionConfirmModal`).
Future<bool> showChummeConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(cancelLabel)),
        TextButton(
          style: destructive
              ? TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error)
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Tells the person something with a single button (RN `ActionErrorModal`).
/// [icon] sits above the title. [dismissible] false keeps it up until the
/// button is pressed, for news the screen behind can't carry on from.
Future<void> showChummeNotice(
  BuildContext context, {
  required String title,
  required String message,
  String actionLabel = 'OK',
  Widget? icon,
  bool dismissible = true,
}) => showDialog<void>(
  context: context,
  barrierDismissible: dismissible,
  builder: (context) => AlertDialog(
    icon: icon,
    title: Text(title, textAlign: icon == null ? null : TextAlign.center),
    content: Text(message, textAlign: icon == null ? null : TextAlign.center),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(actionLabel))],
  ),
);

/// A dialog of any other kind: [builder]'s content in the theme's dialog
/// frame, at most [maxWidth] wide and, when given, [maxHeightFactor] of the
/// screen tall. [insetPadding] is the room left round it (Material's default
/// when null).
Future<T?> showChummeDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double maxWidth = 440,
  double? maxHeightFactor,
  EdgeInsets? insetPadding,
}) => showDialog<T>(
  context: context,
  builder: (context) => Dialog(
    insetPadding: insetPadding,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: maxWidth,
        maxHeight: maxHeightFactor == null
            ? double.infinity
            : MediaQuery.sizeOf(context).height * maxHeightFactor,
      ),
      child: builder(context),
    ),
  ),
);
