import 'package:flutter/painting.dart';

import '../../../ds/tokens.dart';

/// The globe HUD's two text styles (RN callout plates and panels): wide-tracked
/// Poppins Bold for names and headings, regular for meta lines. Sizes stay
/// explicit because the HUD runs smaller than the app's type scale.
abstract final class HudText {
  static TextStyle bold(double size, Color color, {double tracking = 1.1}) => TextStyle(
    fontFamily: ChummeType.family,
    fontWeight: ChummeType.bold,
    fontSize: size,
    letterSpacing: tracking,
    color: color,
  );

  static TextStyle regular(double size, Color color) =>
      TextStyle(fontFamily: ChummeType.family, fontSize: size, letterSpacing: 0.3, color: color);
}
