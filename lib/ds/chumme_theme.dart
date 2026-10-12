import 'package:flutter/material.dart';

import 'tokens.dart';

/// App-wide Material theme, built from the design tokens in `tokens.dart`.
/// Don't put raw colours here — add them to the palette first.
ThemeData buildChummeTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: ChummeColors.brandPrimary,
        brightness: Brightness.dark,
      ).copyWith(
        primary: ChummeColors.brandPrimary,
        onPrimary: ChummeColors.textOnBrand,
        surface: ChummeColors.bgApp,
        onSurface: ChummeColors.textPrimary,
        error: ChummePalette.coral400,
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: ChummeColors.bgApp,
    fontFamily: ChummeType.family,
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: ChummeColors.bgCanvas),
  );
}
