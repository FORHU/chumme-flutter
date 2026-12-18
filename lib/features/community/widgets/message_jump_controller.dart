import 'package:flutter/foundation.dart';

/// Asks a list (the chat, or the Posts feed) to scroll to a message and flash
/// it, from outside the list: the pinned banner sits above the room's tabs.
class MessageJumpController extends ChangeNotifier {
  String? _target;

  void jumpTo(String messageId) {
    _target = messageId;
    notifyListeners();
  }

  /// The pending request, cleared so it's handled once.
  String? take() {
    final target = _target;
    _target = null;
    return target;
  }
}
