import 'package:flutter/widgets.dart';

/// Tapping anywhere nothing else answers closes the keyboard (RN
/// `Keyboard.dismiss` on a background press). Wraps the whole app, so every
/// form behaves the same.
///
/// Buttons, rows and the text fields themselves still get their taps: in the
/// gesture arena the deepest tap wins, so this one only fires on empty space.
class TapOutsideClosesKeyboard extends StatelessWidget {
  const TapOutsideClosesKeyboard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      GestureDetector(onTap: () => FocusManager.instance.primaryFocus?.unfocus(), child: child);
}
