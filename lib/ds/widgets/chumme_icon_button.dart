import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../chumme_theme.dart';
import '../effects.dart';
import '../tokens.dart';
import 'chumme_pressable.dart';

enum ChummeIconButtonTone {
  /// Frosted glass circle. Chrome over content: back, more, mic.
  ghost,

  /// Flat brand fill with a coloured glow.
  brand,
}

/// Round icon button. Port of RN `modules/chumme-ds/components/IconButton.tsx`.
///
/// [icon] picks up the tone's colour and a size proportional to the button
/// from [IconTheme], so a bare `Icon(PhosphorIconsRegular.caretLeft)` is
/// enough. Swapping the icon (mic ↔ mic-slash) cross-fades with a small pop
/// instead of snapping.
///
/// Icon-only, so [semanticLabel] is required: it's all a screen reader gets.
class ChummeIconButton extends StatelessWidget {
  const ChummeIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.tone = ChummeIconButtonTone.ghost,
    this.size = 44,
  });

  final Widget icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final ChummeIconButtonTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final brand = tone == ChummeIconButtonTone.brand;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    // AnimatedSwitcher only transitions when the child's key changes; a new
    // glyph in the same `Icon` widget keeps the key, so key on the glyph.
    final glyph = icon;
    final keyed = KeyedSubtree(key: glyph is Icon ? ValueKey(glyph.icon) : glyph.key, child: glyph);

    final face = IconTheme.merge(
      // 18–20 on 44 in RN.
      data: IconThemeData(color: brand ? c.textOnBrand : c.textPrimary, size: size * 0.42),
      child: AnimatedSwitcher(
        duration: reduceMotion ? Duration.zero : ChummeMotion.state,
        switchInCurve: ChummeMotion.stateCurve,
        switchOutCurve: ChummeMotion.stateCurve,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: 0.6, end: 1.0).animate(animation),
            child: child,
          ),
        ),
        child: keyed,
      ),
    );

    final border = CircleBorder(side: BorderSide(color: c.hairlineLight));
    final Widget surface = brand
        ? DecoratedBox(
            decoration: ShapeDecoration(
              shape: border,
              color: chumme.fills.brandBtn,
              shadows: chumme.shadows.btn,
            ),
            child: Center(child: face),
          )
        : ClipOval(
            child: BackdropFilter.grouped(
              filter: ImageFilter.blur(sigmaX: ChummeBlur.glass, sigmaY: ChummeBlur.glass),
              child: DecoratedBox(
                decoration: ShapeDecoration(shape: border, color: c.glassSurface),
                child: Center(child: face),
              ),
            ),
          );

    return ChummePressable(
      onPressed: onPressed,
      focusShape: const CircleBorder(),
      pressedScale: ChummeMotion.pressScaleIcon,
      semanticLabel: semanticLabel,
      tapPadding: ChummePressable.tapPaddingFor(context, Size.square(size)),
      child: SizedBox.square(dimension: size, child: surface),
    );
  }
}
