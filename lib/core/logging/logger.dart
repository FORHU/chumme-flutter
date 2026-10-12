import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// App-wide logger, the counterpart of RN `utils/logger`.
///
/// Debug and info lines only print in debug builds. Warnings and errors also
/// become Sentry breadcrumbs, and errors with an exception are reported.
abstract final class Log {
  static void debug(String message) {
    if (kDebugMode) debugPrint('[D] $message');
  }

  static void info(String message) {
    if (kDebugMode) debugPrint('[I] $message');
  }

  static void warn(String message) {
    if (kDebugMode) debugPrint('[W] $message');
    Sentry.addBreadcrumb(Breadcrumb(message: message, level: SentryLevel.warning));
  }

  static void error(String message, [Object? error, StackTrace? stackTrace]) {
    if (kDebugMode) {
      debugPrint('[E] $message${error != null ? ': $error' : ''}');
      if (stackTrace != null) debugPrint('$stackTrace');
    }
    Sentry.addBreadcrumb(Breadcrumb(message: message, level: SentryLevel.error));
    if (error != null) Sentry.captureException(error, stackTrace: stackTrace);
  }
}
