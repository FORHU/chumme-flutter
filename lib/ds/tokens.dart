import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// Chumme Design System — token layer.
///
/// Ported 1:1 from RN `chumme-app-v3/modules/chumme-ds/theme/tokens.ts`.
/// Widgets reference THESE, never raw hex, so a brand change stays a one-file
/// edit. Gradients and shadows live in `effects.dart`.
///
/// Fonts: the kit specifies Baloo 2 + Nunito Sans; neither is bundled, so
/// Poppins stands in (see [ChummeType]).

// ── Base palette ─────────────────────────────────────────────────────────────
// Every raw colour in the app lives here. A rebrand is an edit to this block
// and nothing else.
abstract final class ChummePalette {
  static const black = Color(0xFF000000);
  static const blackVoid = Color(0xFF0B0709);
  static const scrim = Color(0xFF080406);
  static const maroon950 = Color(0xFF120A0D);
  static const maroon900 = Color(0xFF170D10);
  static const maroon800 = Color(0xFF201519);
  static const maroon700 = Color(0xFF2A1B20);
  static const maroon650 = Color(0xFF2E1D23);
  static const maroon600 = Color(0xFF3A232A);
  static const purple900 = Color(0xFF1A0E24);
  static const purple700 = Color(0xFF3A1B52);
  static const purple500 = Color(0xFF5C2D7E);
  static const burgundy = Color(0xFF2A0512);
  static const pink800 = Color(0xFF6B1033);
  static const pink750 = Color(0xFF8E2F50);
  static const pink700 = Color(0xFF7A2748);
  static const pink620 = Color(0xFFC04A72);
  static const pink650 = Color(0xFFA53860);
  static const pink600 = Color(0xFF9D3156);
  static const pink500 = Color(0xFFCF4278);
  static const pink550 = Color(0xFFC9527D);
  static const pink660 = Color(0xFFA83A61);
  // theme.ts `vibrant`. One step off pink400 — the two drifted apart when the
  // kit was ported; kept distinct so neither surface shifts.
  static const pink450 = Color(0xFFE8548C);
  static const pink400 = Color(0xFFE85C8F);
  static const pink350 = Color(0xFFFF6FA3);
  static const pink300 = Color(0xFFFF86AC);
  static const roseGlow = Color(0xFFFF5F96);
  static const ember500 = Color(0xFFFF7A45);
  static const ember300 = Color(0xFFFFB27A);
  static const white = Color(0xFFFFFFFF);
  static const fog100 = Color(0xFFF4EEF0);
  static const fog300 = Color(0xFFCDC0C5);
  static const fog500 = Color(0xFFA8969D);
  static const fog700 = Color(0xFF786870);
  static const fog800 = Color(0xFF5A4C53);
  static const fog900 = Color(0xFF453940);
  // functional
  static const mint400 = Color(0xFF34D399);
  static const mint500 = Color(0xFF10B981);
  static const mint700 = Color(0xFF14805E);
  static const coral400 = Color(0xFFFF6B6B);
  static const coral500 = Color(0xFFE14B4B);
  static const coral600 = Color(0xFFD63A44);
  static const gold300 = Color(0xFFFFE38A);
  static const gold400 = Color(0xFFFBBF24);
  static const gold500 = Color(0xFFD9A016);
  static const cyan400 = Color(0xFF22D3EE);
  static const cyan500 = Color(0xFF0EA5C4);
  static const cyan700 = Color(0xFF0B7A99);
  static const orange500 = Color(0xFFFF7A1A);
  static const violet500 = Color(0xFF8B5CF6);
  static const rose400 = Color(0xFFFB7185);

  // ── Legacy one-offs ──
  // Off-system values carried over exactly from pre-token screens so the token
  // migration changes nothing visually. Each is a candidate to fold into a
  // system colour later — that's a design decision, not part of the migration.
  /// Auth/permissions screen ground — one step off `blackVoid` (#0b0709).
  static const inkMaroon = Color(0xFF0A0609);
  static const duskMaroon = Color(0xFF1A0F14);
  static const duskPlum = Color(0xFF0F0A12);

  /// Onboarding button sweep.
  static const magenta500 = Color(0xFFFF1B7C);
  static const orchid500 = Color(0xFFD946A6);
  static const blush100 = Color(0xFFFBCFE8);
  static const grey950 = Color(0xFF0A0A0A);
  static const grey940 = Color(0xFF111111);
  static const grey930 = Color(0xFF121212);
  static const grey920 = Color(0xFF161616);
  static const grey900 = Color(0xFF191919);
  static const grey880 = Color(0xFF222222);
  static const grey870 = Color(0xFF232323);
  static const grey860 = Color(0xFF242424);
  static const grey800 = Color(0xFF333333);
  static const grey750 = Color(0xFF444444);
  static const grey700 = Color(0xFF555555);
  static const grey650 = Color(0xFF666666);
  static const grey550 = Color(0xFF888888);
  static const grey50 = Color(0xFFF5F5F5);
  static const grey910 = Color(0xFF1E1E1E);
  static const grey600 = Color(0xFF646464);
  static const slate300 = Color(0xFFCBD5E1);
  static const slate200 = Color(0xFFE2E8F0);
  static const plum850 = Color(0xFF1A1025);
  static const indigo400 = Color(0xFF818CF8);
  static const hotPink400 = Color(0xFFFF449F);
  static const hotPink350 = Color(0xFFFF69B4);
  static const green550 = Color(0xFF4CAF50);
  static const red550 = Color(0xFFF44336);
  static const sky400 = Color(0xFF4FC3F7);

  /// Expo template link colour (ThemedText `link`).
  static const cyan800 = Color(0xFF0A7EA4);
  static const ink990 = Color(0xFF0A0A0D);
  static const ink975 = Color(0xFF0D0D12);
  static const ink970 = Color(0xFF0C0A0E);
  static const ink950 = Color(0xFF0F0F14);
  static const ink900 = Color(0xFF14141C);
  static const grey935 = Color(0xFF141414);
  static const maroon925 = Color(0xFF1A1015);
  static const mauve800 = Color(0xFF3A2A30);
  static const mauve600 = Color(0xFF5F5257);
  static const mauve400 = Color(0xFF9B8B91);
  static const red600 = Color(0xFFDC2626);
  static const red300 = Color(0xFFFF4444);
  static const pureRed = Color(0xFFFF0000);
  static const flame500 = Color(0xFFEB5757);
  static const coral300 = Color(0xFFFF8A8A);
  static const orange400 = Color(0xFFF5A623);

  /// Native globe atmosphere (Mapbox fog): ground, horizon, space.
  static const globeFog = Color(0xFF2E323E);
  static const globeHorizon = Color(0xFF161922);
  static const globeSpace = Color(0xFF08080E);
  static const wine800 = Color(0xFF401E2A);
  static const magenta600 = Color(0xFFD7067E);
  static const amber500 = Color(0xFFF59E0B);
  static const indigo500 = Color(0xFF6366F1);
  static const slate900 = Color(0xFF0F172A);
  static const slate800 = Color(0xFF1F2933);
  static const plum950 = Color(0xFF0A0514);
  static const plum900 = Color(0xFF0F0820);
  static const plum800 = Color(0xFF1F1333);
  static const plum700 = Color(0xFF2D1B4E);

  /// The brand pink before the v4 pass (was `vibrant`).
  static const pinkLegacy = Color(0xFFD3427B);
  static const pinkLegacyDark = Color(0xFF670D2F);
  static const hotPink500 = Color(0xFFFF4D9F);
  static const hotPink300 = Color(0xFFFF7EB3);
  static const green400 = Color(0xFF4ADE80);
  static const green500 = Color(0xFF22C55E);
  static const green600 = Color(0xFF45A049);
  static const emerald600 = Color(0xFF059669);
  static const yellow400 = Color(0xFFFACC15);
  static const yellow500 = Color(0xFFEAB308);
  static const blue500 = Color(0xFF2196F3);
  static const blue600 = Color(0xFF1E88E5);
  static const red400 = Color(0xFFF87171);
  static const red450 = Color(0xFFEF4444);
  static const red500 = Color(0xFFFF4B2B);
  static const rose500 = Color(0xFFFF416C);

  // ── Light theme ──
  // Warm paper grounds under white cards, and a lavender wash for the cosmos.
  static const paper50 = Color(0xFFFBF5F7);
  static const paper100 = Color(0xFFF6EDF0);
  static const paper200 = Color(0xFFF0E1E7);
  static const lavender100 = Color(0xFFF1E6F7);
  static const lavender200 = Color(0xFFE3D0EF);
  static const lavender300 = Color(0xFFC9A8E0);

  /// No colour: a clear fill, border or barrier.
  static const transparent = Color(0x00000000);

  /// Black at 8%: the edge and drop shadow of a light card on a dark ground.
  static const shadow8 = Color(0x14000000);

  /// Black at 40%: a panel's drop shadow, or the top of a scrim over a photo.
  static const shadow40 = Color(0x66000000);

  /// Black at 50% and 80%: a floating card's drop shadow, and the shadow
  /// that keeps a label readable over the globe.
  static const shadow50 = Color(0x80000000);
  static const shadow80 = Color(0xCC000000);

  /// [scrim] at 0%, 30%, 75% and 97%: the steps of the onboarding gradient.
  static const scrim0 = Color(0x00080406);
  static const scrim30 = Color(0x4D080406);
  static const scrim75 = Color(0xBF080406);
  static const scrim97 = Color(0xF7080406);

  // Third-party marks, in their owners' colours (the "G" of Sign in with
  // Google, and the badges on Facebook / Instagram link previews). YouTube's
  // red is [pureRed].
  static const googleBlue = Color(0xFF4285F4);
  static const googleGreen = Color(0xFF34A853);
  static const googleYellow = Color(0xFFFBBC05);
  static const googleRed = Color(0xFFEA4335);

  /// The label colour Google's button guidelines give for a light button.
  static const googleInk = Color(0xFF1F1F1F);
  static const facebookBlue = Color(0xFF1877F2);
  static const instagramPink = Color(0xFFE1306C);

  /// Fallback Circle colours, by list position, for Circles created without a
  /// theme (RN `constants/communityColors.ts`).
  static const communityPresets = [
    Color(0xFFA53860),
    Color(0xFFEF88AD),
    Color(0xFF670D2F),
    Color(0xFFF4C2A0),
    Color(0xFF8B3A52),
    Color(0xFFD14D8C),
    Color(0xFFB03D6B),
    Color(0xFFEF5EAD),
    Color(0xFFFF8F50),
    Color(0xFFFFAD7A),
    Color(0xFFFFCBA4),
    Color(0xFFFFBC8F),
  ];

  /// Stand-in grounds for cover art that has no image (RN `AlbumArt`). A
  /// song keeps the same one, picked from its title.
  static const artworkTints = [
    Color(0xFF8B2252),
    Color(0xFF6B3FA0),
    Color(0xFF2E5090),
    Color(0xFF1A6B5A),
    Color(0xFF7B4B2A),
    Color(0xFF5A3D7A),
  ];

  // The temporary Circles tab designs (`community/designs`): a muted rose
  // accent, jewel-toned tags and region ranks, and their globe and fields.
  static const circlesRose = Color(0xFFC0406E);
  static const circlesPlum = Color(0xFF8B6BB8);
  static const circlesTeal = Color(0xFF3E9A8C);
  static const circlesAmber = Color(0xFFC4893A);
  static const circlesSteel = Color(0xFF5A87B0);
  static const circlesSage = Color(0xFF7E9A68);
  static const circlesBrick = Color(0xFFC0504A);
  static const circlesCopper = Color(0xFFC4783A);
  static const circlesOchre = Color(0xFFBF9E45);
  static const circlesLive = Color(0xFF3FB68B);

  /// The Circles globe's loading stand-in at night.
  static const circlesOcean = Color(0xFF1F1F1F);

  /// The Circles globe's heat at night, few to many: violet haze, dusty rose,
  /// soft coral, apricot, pale amber, cream. Brighter at every step, so the
  /// busiest spot is the brightest; warm and muted against Standard's cool
  /// faded night. The two haze stops carry the alpha that softens each glow.
  static const circlesHeatNight = [
    Color(0x4D8C6FB0),
    Color(0x99B87AA6),
    Color(0xFFDE8F8F),
    Color(0xFFEDB07E),
    Color(0xFFF6D49B),
    Color(0xFFFFF2DA),
  ];

  /// The heat by day: lavender haze, orchid, rose, deep rose, berry, plum.
  /// Deeper at every step, since a bright core would vanish on pale land.
  static const circlesHeatDay = [
    Color(0x4DB9A6DE),
    Color(0x99C98BB8),
    Color(0xFFC9688A),
    Color(0xFFB04E6E),
    Color(0xFF8E3A5E),
    Color(0xFF6B2950),
  ];
  static const circlesField = Color(0xFF22161B);
  static const circlesFieldBorder = Color(0xFF35252C);
  static const circlesCard = Color(0xFF1D1317);
  static const circlesCardBorder = Color(0xFF2E2026);
  static const circlesHint = Color(0xFFB8A8AE);
}

// ── Semantic colors ──────────────────────────────────────────────────────────
// RN `withAlpha(x, a)` becomes `x.withValues(alpha: a)`. That isn't a const
// expression, so the tinted entries are `final`; everything else is `const`.
abstract final class ChummeColors {
  // surfaces
  static const bgApp = ChummePalette.maroon950;
  static const bgCanvas = ChummePalette.maroon900;
  static const surfaceCard = ChummePalette.maroon800;
  static const surfaceCardHover = ChummePalette.maroon700;
  static const surfaceCardPressed = ChummePalette.maroon600;
  static const cosmosTop = ChummePalette.purple900;
  static const cosmosMid = ChummePalette.purple700;
  static const cosmosGlow = ChummePalette.purple500;
  static const blackVoid = ChummePalette.blackVoid;

  // text
  static const textPrimary = ChummePalette.white;
  static const textSecondary = ChummePalette.fog300;
  static const textMuted = ChummePalette.fog500;
  static const textOnBrand = ChummePalette.white;
  static const fog700 = ChummePalette.fog700;

  // brand
  //
  // Shifted one step down the ramp from the source kit (primary was pink350
  // #ff6fa3, icon grad started at #ff9ec1). Those read hot on a maroon ground
  // and put white labels below 3:1. primary now matches styles/theme.ts
  // `vibrant` — the documented on-dark accent at 5.65:1 — and hover/pressed keep
  // their original lighter/darker relationship to it.
  static const brandPrimary = ChummePalette.pink400;
  static const brandPrimaryHover = ChummePalette.pink350;
  static const brandPrimaryPressed = ChummePalette.pink500;
  static const brandAccent = ChummePalette.roseGlow;

  /// Icon-tile fill. White glyphs on the end stop clear 4.5:1.
  static const brandIconGradStart = ChummePalette.pink550;
  static const brandIconGradEnd = ChummePalette.pink660;
  static const pink300 = ChummePalette.pink300;
  static const pink500 = ChummePalette.pink500;

  // ember (globe city-lights)
  static const accentEmber = ChummePalette.ember500;
  static const accentEmberSoft = ChummePalette.ember300;

  // live sport (RN `functional.live`): status, live cards, the fan-room pill
  static const live = ChummePalette.orange500;
  static final liveBorder = ChummePalette.orange500.withValues(alpha: 0.4);

  // borders + glass
  static final borderSubtle = ChummePalette.fog100.withValues(alpha: 0.08);
  static final borderStrong = ChummePalette.fog100.withValues(alpha: 0.16);
  static final borderBrand = ChummePalette.pink500.withValues(alpha: 0.45);
  static final glassSurface = ChummePalette.maroon700.withValues(alpha: 0.55);
  static final glassSurfaceStrong = ChummePalette.maroon650.withValues(alpha: 0.74);
  static final hairlineLight = ChummePalette.white.withValues(alpha: 0.1);
  static final hairlineFaint = ChummePalette.white.withValues(alpha: 0.05);
  static final glowBrand = ChummePalette.pink350.withValues(alpha: 0.42);
  static final glowViolet = ChummePalette.violet500.withValues(alpha: 0.28);

  // fandom bias accents
  static const biasViolet = ChummePalette.violet500;
  static const biasCyan = ChummePalette.cyan400;
  static const biasGold = ChummePalette.gold400;
  static const biasRose = ChummePalette.rose400;
  static const biasMint = ChummePalette.mint400;
}

// ── Spacing (sN === RN space[N] === source --space-N) ────────────────────────
abstract final class ChummeSpace {
  static const double s1 = 4;
  static const double s2 = 8;
  static const double s3 = 12;
  static const double s4 = 16;
  static const double s5 = 20;
  static const double s6 = 24;
  static const double s7 = 32;
  static const double s8 = 40;
  static const double s9 = 56;
  static const double s10 = 72;
}

// ── Radius ───────────────────────────────────────────────────────────────────
abstract final class ChummeRadius {
  static const double sm = 10;
  static const double md = 16;
  static const double lg = 22;
  static const double pill = 999;
  static const double iconTile = 18;
}

// ── Typography ───────────────────────────────────────────────────────────────
// RN picks the weight by family name (`Poppins-Bold`); here it's one `Poppins`
// family (pubspec.yaml) and the weight goes on the TextStyle. RN `font.display`
// and `font.bodyBold` → [bold]; `font.body` → the default w400.
abstract final class ChummeType {
  static const family = 'Poppins';
  static const bold = FontWeight.w700;

  // sizes
  static const double displayXl = 44;
  static const double displayLg = 34;
  static const double displayMd = 28;
  static const double title = 22;
  static const double subtitle = 17;
  static const double body = 15;
  static const double bodySm = 13;
  static const double caption = 11;

  // tracking (letterSpacing, logical px — same absolute units as RN)
  static const double trackingTight = -0.2;
  static const double trackingNormal = 0;
  static const double trackingWide = 0.3; // ~0.02em at UI sizes
}

// ── State opacity ────────────────────────────────────────────────────────────
abstract final class ChummeOpacity {
  /// RN Button `disabled`.
  static const double disabled = 0.45;

  /// RN Button while held.
  static const double pressed = 0.9;
}

// ── Motion ───────────────────────────────────────────────────────────────────
// RN has no motion tokens; these are the values its components hard-code.
// Widgets skip motion when `MediaQuery.disableAnimationsOf(context)` is true
// (RN `useReducedMotion`).
abstract final class ChummeMotion {
  /// Press in and out. RN GradientButton: withTiming 100ms, Easing.out(quad).
  static const press = Duration(milliseconds: 100);
  static const pressCurve = Curves.easeOutQuad;

  /// RN GradientButton press scale.
  static const double pressScale = 0.94;

  /// Round icon buttons are small, so they dip further to read as pressed.
  static const double pressScaleIcon = 0.9;

  /// Cards barely move. RN GlassSurface `pressed`.
  static const double pressScaleSurface = 0.99;

  /// A control changing state (loading, disabled, an image arriving). Not in
  /// RN, which snaps.
  static const state = Duration(milliseconds: 200);
  static const stateCurve = Curves.easeOutCubic;

  /// One half-cycle of a looping "live" pulse (the dot on a live badge, a
  /// live icon tile's glow).
  static const pulse = Duration(milliseconds: 900);
  static const pulseCurve = Curves.easeInOut;
}
