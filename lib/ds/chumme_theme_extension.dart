import 'package:flutter/material.dart';

import 'effects.dart';
import 'tokens.dart';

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

  static final light = ChummeTheme(
    colors: ChummeThemeColors.light,
    fills: ChummeThemeFills.light,
    gradients: ChummeThemeGradients.light,
    shadows: ChummeThemeShadows.light,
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

  /// Warm paper ground under white cards, with the maroon ramp turned into ink.
  ///
  /// The brand pink steps down a shade from dark mode ([ChummePalette.pink620]
  /// for pink400): the on-dark accent is too pale for icons and the XP meter on
  /// white. Muted text is [ChummePalette.fog700], 4.8:1 on the page ground.
  /// Hairlines and borders are the same ink as the text, at the same alphas
  /// the dark theme uses for fog.
  static final light = ChummeThemeColors(
    bgApp: ChummePalette.paper50,
    bgCanvas: ChummePalette.paper100,
    surfaceCard: ChummePalette.white,
    surfaceCardHover: ChummePalette.paper100,
    surfaceCardPressed: ChummePalette.paper200,
    cosmosTop: ChummePalette.lavender100,
    cosmosMid: ChummePalette.lavender200,
    cosmosGlow: ChummePalette.lavender300,
    blackVoid: ChummePalette.white,
    textPrimary: ChummePalette.maroon700,
    textSecondary: ChummePalette.fog800,
    textMuted: ChummePalette.fog700,
    textOnBrand: ChummePalette.white,
    // Only the sheet drag handle reads this; fog700 would be too heavy on white.
    fog700: ChummePalette.fog300,
    brandPrimary: ChummePalette.pink620,
    brandPrimaryHover: ChummePalette.pink650,
    brandPrimaryPressed: ChummePalette.pink750,
    brandAccent: ChummePalette.pink450,
    brandIconGradStart: ChummeColors.brandIconGradStart,
    brandIconGradEnd: ChummeColors.brandIconGradEnd,
    pink300: ChummePalette.pink500,
    pink500: ChummePalette.pink600,
    accentEmber: ChummePalette.ember500,
    accentEmberSoft: ChummePalette.ember300,
    borderSubtle: ChummePalette.maroon900.withValues(alpha: 0.08),
    borderStrong: ChummePalette.maroon900.withValues(alpha: 0.16),
    borderBrand: ChummePalette.pink500.withValues(alpha: 0.45),
    glassSurface: ChummePalette.white.withValues(alpha: 0.72),
    // The XP meter's track: it has to read against a white card.
    glassSurfaceStrong: ChummePalette.maroon800.withValues(alpha: 0.1),
    hairlineLight: ChummePalette.maroon900.withValues(alpha: 0.1),
    hairlineFaint: ChummePalette.maroon900.withValues(alpha: 0.05),
    glowBrand: ChummePalette.pink500.withValues(alpha: 0.25),
    glowViolet: ChummePalette.violet500.withValues(alpha: 0.18),
    biasViolet: ChummePalette.violet500,
    biasCyan: ChummePalette.cyan500,
    biasGold: ChummePalette.gold500,
    biasRose: ChummePalette.rose500,
    biasMint: ChummePalette.mint500,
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

/// Instance mirror of [ChummeFills]. The flat fills hold white labels at
/// 6.3:1, so light mode keeps them.
@immutable
class ChummeThemeFills {
  const ChummeThemeFills({required this.brandBtn, required this.brandIcon});

  static const dark = ChummeThemeFills(
    brandBtn: ChummeFills.brandBtn,
    brandIcon: ChummeFills.brandIcon,
  );

  static const light = dark;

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

  /// Same as dark, but the card sheen is stronger: 5% white doesn't show on a
  /// white card.
  static final light = ChummeThemeGradients(
    brandIcon: ChummeGradients.brandIcon,
    brandBtn: ChummeGradients.brandBtn,
    iconTileGloss: ChummeGradients.iconTileGloss,
    holo: ChummeGradients.holo,
    cardSheen: LinearGradient(
      colors: [
        ChummePalette.white.withValues(alpha: 0.6),
        ChummePalette.white.withValues(alpha: 0),
      ],
      stops: const [0, 0.4],
      begin: Alignment.topLeft,
      end: Alignment.bottomCenter,
    ),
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

  /// Soft, close drops: on a pale ground a dark shadow at the dark theme's
  /// strength reads as dirt, not depth.
  static final light = ChummeThemeShadows(
    card: [
      BoxShadow(
        color: ChummePalette.maroon900.withValues(alpha: 0.08),
        offset: const Offset(0, 4),
        blurRadius: 16,
      ),
    ],
    premium: [
      BoxShadow(
        color: ChummePalette.maroon900.withValues(alpha: 0.1),
        offset: const Offset(0, 6),
        blurRadius: 20,
      ),
    ],
    premiumGlow: [
      BoxShadow(
        color: ChummePalette.pink620.withValues(alpha: 0.18),
        offset: const Offset(0, 8),
        blurRadius: 16,
      ),
    ],
    iconTile: [
      BoxShadow(
        color: ChummePalette.pink500.withValues(alpha: 0.18),
        offset: const Offset(0, 4),
        blurRadius: 9,
      ),
    ],
    btn: [
      BoxShadow(
        color: ChummePalette.pink620.withValues(alpha: 0.22),
        offset: const Offset(0, 4),
        blurRadius: 10,
      ),
    ],
    photocard: [
      BoxShadow(
        color: ChummePalette.maroon900.withValues(alpha: 0.22),
        offset: const Offset(0, 10),
        blurRadius: 28,
      ),
    ],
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
