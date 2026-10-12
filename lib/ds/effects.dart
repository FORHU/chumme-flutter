import 'package:flutter/painting.dart';

import 'tokens.dart';

/// Chumme Design System — gradients + shadows.
///
/// Ported 1:1 from RN `chumme-app-v3/modules/chumme-ds/theme/effects.ts`.
///
/// The source web box-shadows are multi-layer (inset sheen + ambient + colored
/// glow); RN could only do one, so each preset there is the dominant layer.
/// Flutter can stack shadows, but these stay single-layer to match what RN
/// actually renders. RN's Android `elevation` has no equivalent here: a
/// [BoxShadow] draws the same on both platforms.
///
/// Radial gradients (the AmbientBackground cosmos) aren't tokens in RN either;
/// they get rebuilt with the components.

// ── Linear gradients ─────────────────────────────────────────────────────────
// RN start/end are unit points (0..1); Flutter [Alignment] is -1..1, so each
// point maps to Alignment(2x - 1, 2y - 1). RN `locations` → `stops`.
abstract final class ChummeGradients {
  // --grad-brand-icon: linear 145deg (icon-tile fill)
  static const brandIcon = LinearGradient(
    colors: [ChummeColors.brandIconGradStart, ChummeColors.brandIconGradEnd],
    begin: Alignment(-0.7, -1), // {x: 0.15, y: 0}
    end: Alignment(0.7, 1), // {x: 0.85, y: 1}
  );

  // --grad-brand-btn: linear 135deg (primary button)
  //
  // Was ['#ff9ec1','#ff6fa3','#e85c8f'] — a filled control needs a darker ground
  // than an on-dark accent, and white on that first stop was ~2.2:1. This ramp
  // is built around styles/theme.ts `fill`/`fillPressed`, so a white label holds
  // at least 4.7:1 across every stop rather than only near the end.
  static const brandBtn = LinearGradient(
    colors: [ChummePalette.pink620, ChummePalette.pink650, ChummePalette.pink750],
    stops: [0, 0.5, 1],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // --grad-icon-tile-gloss: linear 160deg white→transparent (top-left sheen)
  // Dialled back from 0.28: a hard white sheen on top of a bright fill is what
  // reads as "glossy". At 0.12 the tile still catches light without looking wet.
  static final iconTileGloss = LinearGradient(
    colors: [ChummePalette.white.withValues(alpha: 0.12), ChummePalette.white.withValues(alpha: 0)],
    stops: const [0, 0.45],
    begin: Alignment.topLeft,
    end: const Alignment(-0.2, 1), // {x: 0.4, y: 1}
  );

  // --grad-holo: linear 115deg foil (thin top edge / sheen)
  static const holo = LinearGradient(
    colors: [
      ChummePalette.pink300,
      ChummePalette.gold300,
      ChummePalette.violet500,
      ChummePalette.cyan400,
      ChummePalette.pink300,
    ],
    stops: [0, 0.22, 0.45, 0.68, 1],
    begin: Alignment(-1, -0.8), // {x: 0, y: 0.1}
    end: Alignment(1, 0.2), // {x: 1, y: 0.6}
  );

  // --grad-card-sheen: linear 155deg faint white (premium card top-left)
  static final cardSheen = LinearGradient(
    colors: [ChummePalette.white.withValues(alpha: 0.05), ChummePalette.white.withValues(alpha: 0)],
    stops: const [0, 0.4],
    begin: Alignment.topLeft,
    end: Alignment.bottomCenter, // {x: 0.5, y: 1}
  );
}

// ── Solid fills ──────────────────────────────────────────────────────────────
// Gradients are reserved for live singing moments. Everyday chrome — buttons,
// icon tiles, avatar grounds, photocard frames — uses these flat equivalents,
// each the dominant stop of the gradient it replaces.
abstract final class ChummeFills {
  /// Primary button / brand icon button. White label holds 6.3:1.
  static const brandBtn = ChummePalette.pink650;

  /// Icon tile and avatar ground.
  static const brandIcon = ChummeColors.brandIconGradEnd;
}

// ── Shadows ──────────────────────────────────────────────────────────────────
// Lists so they drop straight into `BoxDecoration.boxShadow`. RN
// shadowColor + shadowOpacity → color.withValues(alpha:), shadowRadius →
// blurRadius, shadowOffset → offset.
abstract final class ChummeShadows {
  // --shadow-card
  static final card = [
    BoxShadow(
      color: ChummePalette.black.withValues(alpha: 0.35),
      offset: const Offset(0, 8),
      blurRadius: 24,
    ),
  ];

  // --shadow-premium (ambient dark drop)
  static final premium = [
    BoxShadow(
      color: ChummePalette.black.withValues(alpha: 0.45),
      offset: const Offset(0, 12),
      blurRadius: 24,
    ),
  ];

  // --shadow-premium-glow (dark drop + brand halo)
  //
  // The three presets below were all >= 0.5 opacity, so every tile and button on
  // a screen carried a lit halo and nothing read as more important than anything
  // else. Roughly halved: the brand tint still separates these surfaces from the
  // background, but they sit on it instead of glowing off it.
  static final premiumGlow = [
    BoxShadow(
      color: ChummeColors.brandPrimary.withValues(alpha: 0.24),
      offset: const Offset(0, 8),
      blurRadius: 16,
    ),
  ];

  // --shadow-icon-tile (pink glow under gradient tile)
  static final iconTile = [
    BoxShadow(
      color: ChummeColors.pink500.withValues(alpha: 0.22),
      offset: const Offset(0, 4),
      blurRadius: 9,
    ),
  ];

  // --shadow-btn (colored glow under primary button)
  static final btn = [
    BoxShadow(
      color: ChummeColors.brandPrimary.withValues(alpha: 0.2),
      offset: const Offset(0, 4),
      blurRadius: 10,
    ),
  ];

  // --shadow-photocard
  static final photocard = [
    BoxShadow(
      color: ChummePalette.black.withValues(alpha: 0.5),
      offset: const Offset(0, 10),
      blurRadius: 28,
    ),
  ];
}

abstract final class ChummeBlur {
  /// --blur-glass. In RN this fed BlurView intensity (scaled in GlassSurface);
  /// the GlassSurface port decides how it maps to an ImageFilter sigma.
  static const double glass = 12;
}
