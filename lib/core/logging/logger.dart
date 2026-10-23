import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'redact.dart';

/// App-wide logger, the counterpart of RN `utils/logger`.
///
/// Debug and info lines only print in debug builds. Warnings and errors also
/// become Sentry breadcrumbs, and errors with an exception are reported.
/// Every line goes through [redactSecrets] first, so tokens, passwords and OTP
/// codes stay out of the console and Sentry.
abstract final class Log {
  static void debug(String message) {
    if (kDebugMode) debugPrint('[D] ${redactSecrets(message)}');
  }

  static void info(String message) {
    if (kDebugMode) debugPrint('[I] ${redactSecrets(message)}');
  }

  static void warn(String message) {
    message = redactSecrets(message);
    if (kDebugMode) debugPrint('[W] $message');
    Sentry.addBreadcrumb(Breadcrumb(message: message, level: SentryLevel.warning));
  }

  /// [error] itself is reported as is; `scrubSentryEvent` redacts its text.
  static void error(String message, [Object? error, StackTrace? stackTrace]) {
    message = redactSecrets(message);
    if (kDebugMode) {
      debugPrint('[E] $message${error != null ? ': ${redactSecrets('$error')}' : ''}');
      if (stackTrace != null) debugPrint('$stackTrace');
    }
    Sentry.addBreadcrumb(Breadcrumb(message: message, level: SentryLevel.error));
    if (error != null) Sentry.captureException(error, stackTrace: stackTrace);
  }
}
