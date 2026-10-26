import 'package:flutter/material.dart';

/// Material's own default, named so [ChummeToast.toast] can fall back to it.
const _defaultDuration = Duration(milliseconds: 4000);

/// How long an Undo stays on offer after removing something.
const undoWindow = Duration(seconds: 5);

/// The one toast. Looks come from the theme's snackbar (floating card); this
/// fixes the behaviour: a new toast replaces the one showing instead of
/// queueing behind it, and an optional [title] reads as a bold first line.
extension ChummeToast on ScaffoldMessengerState {
  /// [actionLabel] + [onAction] add a button. The toast still goes after
  /// [duration]: Material would otherwise keep one with an action up for good.
  void toast(
    String message, {
    String? title,
    Duration? duration,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    this
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: duration ?? _defaultDuration,
          persist: false,
          action: onAction == null
              ? null
              : SnackBarAction(label: actionLabel ?? 'OK', onPressed: onAction),
          content: title == null
              ? Text(message)
              : Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$title\n',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: message),
                    ],
                  ),
                ),
        ),
      );
  }

  /// Says what was just removed, with Undo for [undoWindow].
  void undoToast(String message, VoidCallback onUndo) =>
      toast(message, duration: undoWindow, actionLabel: 'Undo', onAction: onUndo);
}

/// [ChummeToast.toast] on [context]'s messenger. Across an `await`, take the
/// messenger first (`ScaffoldMessenger.of(context)`) and call `toast` on it.
void showChummeToast(BuildContext context, String message, {String? title, Duration? duration}) =>
    ScaffoldMessenger.maybeOf(context)?.toast(message, title: title, duration: duration);
