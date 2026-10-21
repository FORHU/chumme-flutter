import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../chumme_theme.dart';
import '../effects.dart';
import '../tokens.dart';
import 'chumme_pressable.dart';

/// Premium glass card: backdrop blur, translucent glass fill, light-catching
/// hairline. The base for list and feature cards. Port of RN
/// `modules/chumme-ds/components/GlassSurface.tsx`.
///
/// Differences from RN, all visible:
/// - The blur is real. RN sits it on an opaque `surfaceCard` base (so Android
///   elevation casts), which means it never shows what's behind. Here the
///   ambient background comes through, frosted.
/// - The drop shadow is painted only outside the card. A [BoxShadow] would also
///   draw under the translucent fill and muddy the glass.
/// - The hairline is lit from above: brighter on the top edge, fading toward
///   the bottom, so the card catches light instead of being outlined.
/// - [holo] adds the 3dp brand top edge and the brand-glow shadow, and
///   toggling it fades between the two.
///
/// Tappable when [onPressed] is set: a 0.99 dip like RN, plus the shared
/// focus and semantics from [ChummePressable]. The child's text is merged into
/// the one button a screen reader hears.
///
/// Blur cost: every surface on screen is its own backdrop pass. In a scrolling
/// list, wrap the list in a [BackdropGroup] so they share one.
class ChummeGlassSurface extends StatelessWidget {
  const ChummeGlassSurface({
    super.key,
    required this.child,
    this.holo = false,
    this.onPressed,
    this.onLongPress,
    this.longPressHint,
    this.padding = EdgeInsets.zero,
    this.semanticLabel,
  });

  final Widget child;
  final bool holo;
  final VoidCallback? onPressed;

  /// See [ChummePressable.onLongPress].
  final VoidCallback? onLongPress;
  final String? longPressHint;

  /// RN `contentStyle` padding.
  final EdgeInsetsGeometry padding;

  /// Replaces the merged child text for screen readers. Only used when
  /// tappable.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : ChummeMotion.state;
    final radius = BorderRadius.circular(ChummeRadius.md);

    final surface = TweenAnimationBuilder<double>(
      tween: Tween(end: holo ? 1 : 0),
      duration: duration,
      curve: ChummeMotion.stateCurve,
      builder: (context, h, content) => CustomPaint(
        painter: _OutsetShadowPainter(
          radius: radius,
          shadows: BoxShadow.lerpList(chumme.shadows.premium, chumme.shadows.premiumGlow, h)!,
        ),
        foregroundPainter: _LitHairlinePainter(
          radius: radius,
          top: c.hairlineLight,
          bottom: c.hairlineFaint,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter.grouped(
            // --blur-glass is a CSS blur radius, which is a sigma.
            filter: ImageFilter.blur(sigmaX: ChummeBlur.glass, sigmaY: ChummeBlur.glass),
            child: ColoredBox(
              color: c.glassSurface,
              child: Stack(
                // Hand a tight size straight to the content, so a card
                // stretched to its row's height (IntrinsicHeight) can lay its
                // content out against that height.
                fit: StackFit.passthrough,
                children: [
                  Padding(padding: padding, child: content),
                  if (h > 0)
                    PositionedDirectional(
                      top: 0,
                      start: 0,
                      end: 0,
                      height: 3,
                      child: ColoredBox(color: c.brandPrimary.withValues(alpha: h)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      child: child,
    );

    if (onPressed == null) return surface;
    return ChummePressable(
      onPressed: onPressed,
      onLongPress: onLongPress,
      longPressHint: longPressHint,
      focusShape: RoundedRectangleBorder(borderRadius: radius),
      pressedScale: ChummeMotion.pressScaleSurface,
      semanticLabel: semanticLabel,
      child: surface,
    );
  }
}

/// Drop shadows clipped to outside the rounded rect, so a translucent card
/// doesn't show its own shadow through itself.
class _OutsetShadowPainter extends CustomPainter {
  _OutsetShadowPainter({required this.radius, required this.shadows});

  final BorderRadius radius;
  final List<BoxShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = radius.toRRect(Offset.zero & size);
    var reach = 0.0;
    for (final s in shadows) {
      final r = s.blurRadius + s.spreadRadius + s.offset.distance;
      if (r > reach) reach = r;
    }
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).inflate(reach * 2))
      ..addRRect(rrect);

    canvas.save();
    canvas.clipPath(outside);
    for (final s in shadows) {
      canvas.drawRRect(rrect.shift(s.offset).inflate(s.spreadRadius), s.toPaint());
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OutsetShadowPainter old) =>
      old.radius != radius || !_sameShadows(old.shadows, shadows);

  static bool _sameShadows(List<BoxShadow> a, List<BoxShadow> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// 1dp border whose colour runs from [top] down to [bottom].
class _LitHairlinePainter extends CustomPainter {
  _LitHairlinePainter({required this.radius, required this.top, required this.bottom});

  final BorderRadius radius;
  final Color top;
  final Color bottom;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        // Top edge a step brighter than RN's flat hairline, bottom a step
        // fainter; the average matches.
        colors: [
          top.withValues(alpha: top.a * 1.6),
          bottom,
        ],
      ).createShader(rect);
    canvas.drawRRect(radius.toRRect(rect).deflate(0.5), paint);
  }

  @override
  bool shouldRepaint(_LitHairlinePainter old) =>
      old.radius != radius || old.top != top || old.bottom != bottom;
}
