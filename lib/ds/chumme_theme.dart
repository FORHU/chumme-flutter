import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'effects.dart';
import 'tokens.dart';

/// App-wide Material theme, built from the design tokens in `tokens.dart`.
/// Don't put raw colours here — add them to the palette first.
///
/// The [ColorScheme] is spelled out role by role rather than generated from a
/// seed, so every Material default traces back to a token. Widgets that need a
/// token Material has no role for read it from the [ChummeTheme] extension:
/// `context.chumme.colors.bgApp`.
ThemeData buildChummeTheme() {
  final chumme = ChummeTheme.dark;
  final c = chumme.colors;

  final scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: c.brandPrimary,
    onPrimary: c.textOnBrand,
    primaryContainer: chumme.fills.brandBtn,
    onPrimaryContainer: c.textOnBrand,
    inversePrimary: c.brandPrimaryPressed,
    secondary: c.brandAccent,
    onSecondary: c.bgApp,
    secondaryContainer: c.surfaceCardPressed,
    onSecondaryContainer: c.textPrimary,
    tertiary: c.biasViolet,
    onTertiary: c.textPrimary,
    error: ChummePalette.coral400,
    onError: c.bgApp,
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

/// Chumme design tokens as a [ThemeExtension], so widgets read them from the
/// theme instead of the static classes and pick up theme changes.
///
/// Carries the colour-bearing tokens (colours, fills, gradients, shadows).
/// Spacing, radius, type and blur don't vary by theme and stay static
/// ([ChummeSpace], [ChummeRadius], [ChummeType], [ChummeBlur]) so they still
/// work in `const` constructors.
@immutable
class ChummeTheme extends ThemeExtension<ChummeTheme> {
  const ChummeTheme({
    required this.colors,
    required this.fills,
    required this.gradients,
    required this.shadows,
  });

  static final dark = ChummeTheme(
    colors: ChummeThemeColors.dark,
    fills: ChummeThemeFills.dark,
    gradients: ChummeThemeGradients.dark,
    shadows: ChummeThemeShadows.dark,
  );

  final ChummeThemeColors colors;
  final ChummeThemeFills fills;
  final ChummeThemeGradients gradients;
  final ChummeThemeShadows shadows;

  @override
  ChummeTheme copyWith({
    ChummeThemeColors? colors,
    ChummeThemeFills? fills,
    ChummeThemeGradients? gradients,
    ChummeThemeShadows? shadows,
  }) {
    return ChummeTheme(
      colors: colors ?? this.colors,
      fills: fills ?? this.fills,
      gradients: gradients ?? this.gradients,
      shadows: shadows ?? this.shadows,
    );
  }

  @override
  ChummeTheme lerp(covariant ThemeExtension<ChummeTheme>? other, double t) {
    if (other is! ChummeTheme) return this;
    return ChummeTheme(
      colors: ChummeThemeColors.lerp(colors, other.colors, t),
      fills: ChummeThemeFills.lerp(fills, other.fills, t),
      gradients: ChummeThemeGradients.lerp(gradients, other.gradients, t),
      shadows: ChummeThemeShadows.lerp(shadows, other.shadows, t),
    );
  }
}

/// Instance mirror of [ChummeColors].
@immutable
class ChummeThemeColors {
  const ChummeThemeColors({
    required this.bgApp,
    required this.bgCanvas,
    required this.surfaceCard,
    required this.surfaceCardHover,
    required this.surfaceCardPressed,
    required this.cosmosTop,
    required this.cosmosMid,
    required this.cosmosGlow,
    required this.blackVoid,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.textOnBrand,
    required this.fog700,
    required this.brandPrimary,
    required this.brandPrimaryHover,
    required this.brandPrimaryPressed,
    required this.brandAccent,
    required this.brandIconGradStart,
    required this.brandIconGradEnd,
    required this.pink300,
    required this.pink500,
    required this.accentEmber,
    required this.accentEmberSoft,
    required this.borderSubtle,
    required this.borderStrong,
    required this.borderBrand,
    required this.glassSurface,
    required this.glassSurfaceStrong,
    required this.hairlineLight,
    required this.hairlineFaint,
    required this.glowBrand,
    required this.glowViolet,
    required this.biasViolet,
    required this.biasCyan,
    required this.biasGold,
    required this.biasRose,
    required this.biasMint,
  });

  static final dark = ChummeThemeColors(
    bgApp: ChummeColors.bgApp,
    bgCanvas: ChummeColors.bgCanvas,
    surfaceCard: ChummeColors.surfaceCard,
    surfaceCardHover: ChummeColors.surfaceCardHover,
    surfaceCardPressed: ChummeColors.surfaceCardPressed,
    cosmosTop: ChummeColors.cosmosTop,
    cosmosMid: ChummeColors.cosmosMid,
    cosmosGlow: ChummeColors.cosmosGlow,
    blackVoid: ChummeColors.blackVoid,
    textPrimary: ChummeColors.textPrimary,
    textSecondary: ChummeColors.textSecondary,
    textMuted: ChummeColors.textMuted,
    textOnBrand: ChummeColors.textOnBrand,
    fog700: ChummeColors.fog700,
    brandPrimary: ChummeColors.brandPrimary,
    brandPrimaryHover: ChummeColors.brandPrimaryHover,
    brandPrimaryPressed: ChummeColors.brandPrimaryPressed,
    brandAccent: ChummeColors.brandAccent,
    brandIconGradStart: ChummeColors.brandIconGradStart,
    brandIconGradEnd: ChummeColors.brandIconGradEnd,
    pink300: ChummeColors.pink300,
    pink500: ChummeColors.pink500,
    accentEmber: ChummeColors.accentEmber,
    accentEmberSoft: ChummeColors.accentEmberSoft,
    borderSubtle: ChummeColors.borderSubtle,
    borderStrong: ChummeColors.borderStrong,
    borderBrand: ChummeColors.borderBrand,
    glassSurface: ChummeColors.glassSurface,
    glassSurfaceStrong: ChummeColors.glassSurfaceStrong,
    hairlineLight: ChummeColors.hairlineLight,
    hairlineFaint: ChummeColors.hairlineFaint,
    glowBrand: ChummeColors.glowBrand,
    glowViolet: ChummeColors.glowViolet,
    biasViolet: ChummeColors.biasViolet,
    biasCyan: ChummeColors.biasCyan,
    biasGold: ChummeColors.biasGold,
    biasRose: ChummeColors.biasRose,
    biasMint: ChummeColors.biasMint,
  );

  // surfaces
  final Color bgApp;
  final Color bgCanvas;
  final Color surfaceCard;
  final Color surfaceCardHover;
  final Color surfaceCardPressed;
  final Color cosmosTop;
  final Color cosmosMid;
  final Color cosmosGlow;
  final Color blackVoid;

  // text
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color textOnBrand;
  final Color fog700;

  // brand
  final Color brandPrimary;
  final Color brandPrimaryHover;
  final Color brandPrimaryPressed;
  final Color brandAccent;
  final Color brandIconGradStart;
  final Color brandIconGradEnd;
  final Color pink300;
  final Color pink500;

  // ember
  final Color accentEmber;
  final Color accentEmberSoft;

  // borders + glass
  final Color borderSubtle;
  final Color borderStrong;
  final Color borderBrand;
  final Color glassSurface;
  final Color glassSurfaceStrong;
  final Color hairlineLight;
  final Color hairlineFaint;
  final Color glowBrand;
  final Color glowViolet;

  // fandom bias accents
  final Color biasViolet;
  final Color biasCyan;
  final Color biasGold;
  final Color biasRose;
  final Color biasMint;

  static ChummeThemeColors lerp(ChummeThemeColors a, ChummeThemeColors b, double t) {
    Color l(Color x, Color y) => Color.lerp(x, y, t)!;
    return ChummeThemeColors(
      bgApp: l(a.bgApp, b.bgApp),
      bgCanvas: l(a.bgCanvas, b.bgCanvas),
      surfaceCard: l(a.surfaceCard, b.surfaceCard),
      surfaceCardHover: l(a.surfaceCardHover, b.surfaceCardHover),
      surfaceCardPressed: l(a.surfaceCardPressed, b.surfaceCardPressed),
      cosmosTop: l(a.cosmosTop, b.cosmosTop),
      cosmosMid: l(a.cosmosMid, b.cosmosMid),
      cosmosGlow: l(a.cosmosGlow, b.cosmosGlow),
      blackVoid: l(a.blackVoid, b.blackVoid),
      textPrimary: l(a.textPrimary, b.textPrimary),
      textSecondary: l(a.textSecondary, b.textSecondary),
      textMuted: l(a.textMuted, b.textMuted),
      textOnBrand: l(a.textOnBrand, b.textOnBrand),
      fog700: l(a.fog700, b.fog700),
      brandPrimary: l(a.brandPrimary, b.brandPrimary),
      brandPrimaryHover: l(a.brandPrimaryHover, b.brandPrimaryHover),
      brandPrimaryPressed: l(a.brandPrimaryPressed, b.brandPrimaryPressed),
      brandAccent: l(a.brandAccent, b.brandAccent),
      brandIconGradStart: l(a.brandIconGradStart, b.brandIconGradStart),
      brandIconGradEnd: l(a.brandIconGradEnd, b.brandIconGradEnd),
      pink300: l(a.pink300, b.pink300),
      pink500: l(a.pink500, b.pink500),
      accentEmber: l(a.accentEmber, b.accentEmber),
      accentEmberSoft: l(a.accentEmberSoft, b.accentEmberSoft),
      borderSubtle: l(a.borderSubtle, b.borderSubtle),
      borderStrong: l(a.borderStrong, b.borderStrong),
      borderBrand: l(a.borderBrand, b.borderBrand),
      glassSurface: l(a.glassSurface, b.glassSurface),
      glassSurfaceStrong: l(a.glassSurfaceStrong, b.glassSurfaceStrong),
      hairlineLight: l(a.hairlineLight, b.hairlineLight),
      hairlineFaint: l(a.hairlineFaint, b.hairlineFaint),
      glowBrand: l(a.glowBrand, b.glowBrand),
      glowViolet: l(a.glowViolet, b.glowViolet),
      biasViolet: l(a.biasViolet, b.biasViolet),
      biasCyan: l(a.biasCyan, b.biasCyan),
      biasGold: l(a.biasGold, b.biasGold),
      biasRose: l(a.biasRose, b.biasRose),
      biasMint: l(a.biasMint, b.biasMint),
    );
  }
}

/// Instance mirror of [ChummeFills].
@immutable
class ChummeThemeFills {
  const ChummeThemeFills({required this.brandBtn, required this.brandIcon});

  static const dark = ChummeThemeFills(
    brandBtn: ChummeFills.brandBtn,
    brandIcon: ChummeFills.brandIcon,
  );

  final Color brandBtn;
  final Color brandIcon;

  static ChummeThemeFills lerp(ChummeThemeFills a, ChummeThemeFills b, double t) {
    return ChummeThemeFills(
      brandBtn: Color.lerp(a.brandBtn, b.brandBtn, t)!,
      brandIcon: Color.lerp(a.brandIcon, b.brandIcon, t)!,
    );
  }
}

/// Instance mirror of [ChummeGradients].
@immutable
class ChummeThemeGradients {
  const ChummeThemeGradients({
    required this.brandIcon,
    required this.brandBtn,
    required this.iconTileGloss,
    required this.holo,
    required this.cardSheen,
  });

  static final dark = ChummeThemeGradients(
    brandIcon: ChummeGradients.brandIcon,
    brandBtn: ChummeGradients.brandBtn,
    iconTileGloss: ChummeGradients.iconTileGloss,
    holo: ChummeGradients.holo,
    cardSheen: ChummeGradients.cardSheen,
  );

  final LinearGradient brandIcon;
  final LinearGradient brandBtn;
  final LinearGradient iconTileGloss;
  final LinearGradient holo;
  final LinearGradient cardSheen;

  static ChummeThemeGradients lerp(ChummeThemeGradients a, ChummeThemeGradients b, double t) {
    LinearGradient l(LinearGradient x, LinearGradient y) => LinearGradient.lerp(x, y, t)!;
    return ChummeThemeGradients(
      brandIcon: l(a.brandIcon, b.brandIcon),
      brandBtn: l(a.brandBtn, b.brandBtn),
      iconTileGloss: l(a.iconTileGloss, b.iconTileGloss),
      holo: l(a.holo, b.holo),
      cardSheen: l(a.cardSheen, b.cardSheen),
    );
  }
}

/// Instance mirror of [ChummeShadows].
@immutable
class ChummeThemeShadows {
  const ChummeThemeShadows({
    required this.card,
    required this.premium,
    required this.premiumGlow,
    required this.iconTile,
    required this.btn,
    required this.photocard,
  });

  static final dark = ChummeThemeShadows(
    card: ChummeShadows.card,
    premium: ChummeShadows.premium,
    premiumGlow: ChummeShadows.premiumGlow,
    iconTile: ChummeShadows.iconTile,
    btn: ChummeShadows.btn,
    photocard: ChummeShadows.photocard,
  );

  final List<BoxShadow> card;
  final List<BoxShadow> premium;
  final List<BoxShadow> premiumGlow;
  final List<BoxShadow> iconTile;
  final List<BoxShadow> btn;
  final List<BoxShadow> photocard;

  static ChummeThemeShadows lerp(ChummeThemeShadows a, ChummeThemeShadows b, double t) {
    List<BoxShadow> l(List<BoxShadow> x, List<BoxShadow> y) => BoxShadow.lerpList(x, y, t)!;
    return ChummeThemeShadows(
      card: l(a.card, b.card),
      premium: l(a.premium, b.premium),
      premiumGlow: l(a.premiumGlow, b.premiumGlow),
      iconTile: l(a.iconTile, b.iconTile),
      btn: l(a.btn, b.btn),
      photocard: l(a.photocard, b.photocard),
    );
  }
}
