import 'package:flutter/material.dart';

/// Material's own default, named so [ChummeToast.toast] can fall back to it.
const _defaultDuration = Duration(milliseconds: 4000);

/// The one toast. Looks come from the theme's snackbar (floating card); this
/// fixes the behaviour: a new toast replaces the one showing instead of
/// queueing behind it, and an optional [title] reads as a bold first line.
extension ChummeToast on ScaffoldMessengerState {
  void toast(String message, {String? title, Duration? duration}) {
    this
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: duration ?? _defaultDuration,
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
}

/// [ChummeToast.toast] on [context]'s messenger. Across an `await`, take the
/// messenger first (`ScaffoldMessenger.of(context)`) and call `toast` on it.
void showChummeToast(BuildContext context, String message, {String? title, Duration? duration}) =>
    ScaffoldMessenger.maybeOf(context)?.toast(message, title: title, duration: duration);
