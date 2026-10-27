import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'chumme_theme_extension.dart';
import 'tokens.dart';

export 'chumme_theme_extension.dart';

/// App-wide Material theme, built from the design tokens in `tokens.dart`.
/// Don't put raw colours here — add them to the palette first.
///
/// The [ColorScheme] is spelled out role by role rather than generated from a
/// seed, so every Material default traces back to a token. Widgets that need a
/// token Material has no role for read it from the [ChummeTheme] extension:
/// `context.chumme.colors.bgApp`.
///
/// Dark unless [brightness] says otherwise.
ThemeData buildChummeTheme({Brightness brightness = Brightness.dark}) {
  final isDark = brightness == Brightness.dark;
  final chumme = isDark ? ChummeTheme.dark : ChummeTheme.light;
  final c = chumme.colors;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.brandPrimary,
    onPrimary: c.textOnBrand,
    primaryContainer: chumme.fills.brandBtn,
    onPrimaryContainer: c.textOnBrand,
    inversePrimary: c.brandPrimaryPressed,
    secondary: c.brandAccent,
    onSecondary: isDark ? c.bgApp : c.textOnBrand,
    secondaryContainer: c.surfaceCardPressed,
    onSecondaryContainer: c.textPrimary,
    tertiary: c.biasViolet,
    onTertiary: isDark ? c.textPrimary : c.textOnBrand,
    // coral400 is too pale on white; coral600 holds 4.5:1 there.
    error: isDark ? ChummePalette.coral400 : ChummePalette.coral600,
    onError: isDark ? c.bgApp : c.textOnBrand,
    surface: c.bgApp,
    onSurface: c.textPrimary,
    onSurfaceVariant: c.textSecondary,
    surfaceDim: c.bgApp,
    surfaceBright: c.surfaceCardPressed,
    surfaceContainerLowest: c.blackVoid,
    surfaceContainerLow: c.bgCanvas,
    surfaceContainer: c.surfaceCard,
    surfaceContainerHigh: c.surfaceCardHover,
    surfaceContainerHighest: c.surfaceCardPressed,
    inverseSurface: c.textPrimary,
    onInverseSurface: c.bgApp,
    outline: c.borderStrong,
    outlineVariant: c.borderSubtle,
    shadow: ChummePalette.black,
    scrim: ChummePalette.scrim,
    // Surfaces are already explicit tokens; no pink wash on elevated Material.
    surfaceTint: Colors.transparent,
  );

  // Two passes: ThemeData merges [_textTheme] over Material's default
  // typography and applies the font family, and the component themes need that
  // merged result — a ButtonStyle `textStyle` replaces rather than merges, so an
  // unmerged style would lose the family.
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bgApp,
    fontFamily: ChummeType.family,
    textTheme: _textTheme(c),
    extensions: [chumme],
  );
  final t = base.textTheme;

  return base.copyWith(
    // c for colors and scheme for mats. roles and t for text styles.
    inputDecorationTheme: _inputDecorationTheme(c, scheme, t),
    filledButtonTheme: _filledButtonTheme(chumme, t),
    snackBarTheme: _snackBarTheme(c, t),
    bottomSheetTheme: _bottomSheetTheme(c, scheme),
    dialogTheme: _dialogTheme(c, scheme),
    pageTransitionsTheme: _pageTransitions,
  );
}

/// One way to push a screen on every platform: it slides in from the right,
/// and swiping from the left edge goes back. Android's default (a zoom) would
/// make the same app move differently on two phones. Sheets rise from the
/// bottom on their own ([showChummeSheet]).
const _pageTransitions = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: CupertinoPageTransitionsBuilder(),
    TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    TargetPlatform.fuchsia: CupertinoPageTransitionsBuilder(),
    TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
    TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
    TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
  },
);

/// Flutter has no whole-widget opacity in a theme, so disabled colours carry
/// RN Button's `disabled` opacity as alpha instead.
const _disabledOpacity = ChummeOpacity.disabled;

/// Material's 15 type roles on the kit's 8 sizes, nearest size per role.
///
/// The kit has two weights — display/bodyBold ([ChummeType.bold]) and body
/// (w400) — and one body size, so bodyLarge and bodyMedium are the same.
/// Line height isn't a token: Material's per-role multipliers still apply,
/// since ThemeData merges this over its default typography.
TextTheme _textTheme(ChummeThemeColors c) {
  TextStyle bold(double size, [double tracking = ChummeType.trackingNormal]) =>
      TextStyle(fontSize: size, fontWeight: ChummeType.bold, letterSpacing: tracking);
  TextStyle regular(double size) => TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w400,
    letterSpacing: ChummeType.trackingNormal,
  );

  return TextTheme(
    displayLarge: bold(ChummeType.displayXl, ChummeType.trackingTight),
    displayMedium: bold(ChummeType.displayLg, ChummeType.trackingTight),
    displaySmall: bold(ChummeType.displayMd, ChummeType.trackingTight),
    headlineLarge: bold(ChummeType.displayLg, ChummeType.trackingTight),
    headlineMedium: bold(ChummeType.displayMd, ChummeType.trackingTight),
    headlineSmall: bold(ChummeType.title, ChummeType.trackingTight),
    titleLarge: bold(ChummeType.title),
    titleMedium: bold(ChummeType.subtitle),
    titleSmall: bold(ChummeType.body),
    bodyLarge: regular(ChummeType.body),
    bodyMedium: regular(ChummeType.body),
    bodySmall: regular(ChummeType.bodySm),
    // labelLarge is the button label: RN Button `md` is body size in font.display.
    labelLarge: bold(ChummeType.body),
    labelMedium: bold(ChummeType.bodySm),
    labelSmall: bold(ChummeType.caption, ChummeType.trackingWide),
  ).apply(bodyColor: c.textPrimary, displayColor: c.textPrimary);
}

/// Filled field on a card surface. Shape follows RN `Input` (16 radius, 1px
/// border that turns brand on focus); colours are the kit's.
InputDecorationThemeData _inputDecorationTheme(
  ChummeThemeColors c,
  ColorScheme scheme,
  TextTheme t,
) {
  OutlineInputBorder outline(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(ChummeRadius.md),
    borderSide: BorderSide(color: color),
  );
  // Label and icons share one rule: error, then focus, then idle.
  Color accent(Set<WidgetState> states, Color idle) {
    if (states.contains(WidgetState.disabled)) return idle.withValues(alpha: _disabledOpacity);
    if (states.contains(WidgetState.error)) return scheme.error;
    if (states.contains(WidgetState.focused)) return c.brandPrimary;
    return idle;
  }

  return InputDecorationThemeData(
    filled: true,
    fillColor: WidgetStateColor.resolveWith(
      (s) => s.contains(WidgetState.disabled)
          ? c.surfaceCard.withValues(alpha: _disabledOpacity)
          : c.surfaceCard,
    ),
    contentPadding: const EdgeInsets.all(ChummeSpace.s4),
    border: outline(c.borderStrong),
    enabledBorder: outline(c.borderStrong),
    focusedBorder: outline(c.brandPrimary),
    errorBorder: outline(scheme.error),
    focusedErrorBorder: outline(scheme.error),
    disabledBorder: outline(c.borderSubtle),
    labelStyle: WidgetStateTextStyle.resolveWith(
      (s) => t.bodyLarge!.copyWith(color: accent(s, c.textSecondary)),
    ),
    floatingLabelStyle: WidgetStateTextStyle.resolveWith(
      (s) => t.bodyLarge!.copyWith(color: accent(s, c.textSecondary)),
    ),
    hintStyle: t.bodyLarge!.copyWith(color: c.textMuted),
    helperStyle: t.bodySmall!.copyWith(color: c.textSecondary),
    errorStyle: t.bodySmall!.copyWith(color: scheme.error),
    prefixIconColor: WidgetStateColor.resolveWith((s) => accent(s, c.textMuted)),
    suffixIconColor: WidgetStateColor.resolveWith((s) => accent(s, c.textMuted)),
  );
}

/// RN Button `primary`, size `md`: flat brand fill, white label, pill.
/// The `shadow.btn` glow isn't carried over — ButtonStyle only takes a Material
/// elevation, not a [BoxShadow]; widgets that want it wrap the button.
FilledButtonThemeData _filledButtonTheme(ChummeTheme chumme, TextTheme t) {
  final fill = chumme.fills.brandBtn;
  final label = chumme.colors.textOnBrand;

  return FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: fill,
      foregroundColor: label,
      disabledBackgroundColor: fill.withValues(alpha: _disabledOpacity),
      disabledForegroundColor: label.withValues(alpha: _disabledOpacity),
      // 44 is RN Button `md` height; 64 is Material's minimum width.
      minimumSize: const Size(64, 44),
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s6),
      shape: const StadiumBorder(),
      textStyle: t.labelLarge,
    ),
  );
}

/// Floating card-style snackbar. Material's default is an inverse (white)
/// surface, which reads as a hole in a dark maroon UI.
SnackBarThemeData _snackBarTheme(ChummeThemeColors c, TextTheme t) {
  return SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: c.surfaceCardHover,
    contentTextStyle: t.bodyMedium!.copyWith(color: c.textPrimary),
    actionTextColor: c.brandPrimary,
    disabledActionTextColor: c.textMuted,
    closeIconColor: c.textSecondary,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ChummeRadius.md),
      side: BorderSide(color: c.borderStrong),
    ),
    insetPadding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4, vertical: ChummeSpace.s3),
  );
}

BottomSheetThemeData _bottomSheetTheme(ChummeThemeColors c, ColorScheme scheme) {
  return BottomSheetThemeData(
    backgroundColor: c.surfaceCard,
    modalBackgroundColor: c.surfaceCard,
    // Material's modal barrier is black at 54%; same alpha, on the kit's scrim.
    modalBarrierColor: scheme.scrim.withValues(alpha: 0.54),
    // The hairline separates the sheet's top edge from the dark content behind.
    shape: RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(ChummeRadius.lg)),
      side: BorderSide(color: c.hairlineLight),
    ),
    clipBehavior: Clip.antiAlias,
    dragHandleColor: c.fog700,
  );
}

/// The same surface, corners and hairline as a sheet, so a dialog and a sheet
/// read as one family. No surface tint: M3 would wash the card towards the
/// primary colour.
DialogThemeData _dialogTheme(ChummeThemeColors c, ColorScheme scheme) {
  return DialogThemeData(
    backgroundColor: c.surfaceCard,
    surfaceTintColor: Colors.transparent,
    barrierColor: scheme.scrim.withValues(alpha: 0.54),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ChummeRadius.lg),
      side: BorderSide(color: c.hairlineLight),
    ),
    clipBehavior: Clip.antiAlias,
  );
}

extension ChummeThemeContext on BuildContext {
  /// The Chumme tokens for the nearest [Theme], e.g. `context.chumme.colors.bgApp`.
  ChummeTheme get chumme => Theme.of(this).extension<ChummeTheme>()!;
}
