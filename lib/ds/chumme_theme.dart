import 'package:flutter/material.dart';

/// Seed theme so the shell renders in Chumme colours from day one.
///
/// Day 3 replaces this with the full port of RN
/// `modules/chumme-ds/theme/tokens.ts` + `effects.ts` (palette, semantic
/// colours, spacing, radii, type scale, shadows) as `ThemeExtension`s.
/// Values below are copied from that file — don't invent new ones here.
abstract final class ChummeColors {
  static const bgApp = Color(0xFF120A0D); // palette.maroon950
  static const bgCanvas = Color(0xFF170D10); // palette.maroon900
  static const surfaceCard = Color(0xFF201519); // palette.maroon800
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFFCDC0C5); // palette.fog300
  static const textMuted = Color(0xFFA8969D); // palette.fog500
  static const brandPrimary = Color(0xFFE85C8F); // palette.pink400
  static const danger = Color(0xFFFF6B6B); // palette.coral400
}

ThemeData buildChummeTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: ChummeColors.brandPrimary,
        brightness: Brightness.dark,
      ).copyWith(
        primary: ChummeColors.brandPrimary,
        onPrimary: Colors.white,
        surface: ChummeColors.bgApp,
        onSurface: ChummeColors.textPrimary,
        error: ChummeColors.danger,
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: ChummeColors.bgApp,
    fontFamily: 'Poppins',
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: ChummeColors.bgCanvas),
  );
}
