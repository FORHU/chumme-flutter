import 'dart:async';
import 'dart:ui' show VoidCallback;

/// How long every search waits after the last key before it runs, so typing
/// a word filters (or asks the server) once rather than once a letter.
const searchDebounce = Duration(milliseconds: 300);

/// Runs only the last action handed to it, once [delay] has passed without
/// another. One per search field; [cancel] it in the field's `dispose`.
class Debouncer {
  Debouncer([this.delay = searchDebounce]);

  final Duration delay;
  Timer? _timer;

  void call(VoidCallback action) {
    _timer?.cancel();
    _timer = Timer(delay, action);
  }

  /// Drops the waiting action, if any.
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }
}
