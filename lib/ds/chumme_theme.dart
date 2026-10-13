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

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bgApp,
    fontFamily: ChummeType.family,
    navigationBarTheme: _navigationBarTheme(c),
    extensions: [chumme],
  );
}

/// Matches RN `TabItem`: the selected tab's icon and label take the brand pink,
/// the rest sit at 55% white. Label metrics are Material's `labelMedium`
/// defaults, restated because a theme label style replaces them outright.
NavigationBarThemeData _navigationBarTheme(ChummeThemeColors c) {
  final idle = c.textPrimary.withValues(alpha: 0.55);
  Color tint(Set<WidgetState> states) =>
      states.contains(WidgetState.selected) ? c.brandPrimary : idle;

  return NavigationBarThemeData(
    backgroundColor: c.bgCanvas,
    iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: tint(s))),
    labelTextStyle: WidgetStateProperty.resolveWith(
      (s) =>
          TextStyle(fontSize: 12, fontWeight: FontWeight.w500, letterSpacing: 0.5, color: tint(s)),
    ),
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
