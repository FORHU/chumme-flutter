import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../chumme_theme.dart';
import '../effects.dart';
import '../tokens.dart';
import 'chumme_pressable.dart';

enum ChummeButtonVariant {
  /// Flat brand fill with a coloured glow. The main action on a screen.
  primary,

  /// Frosted glass pill with a hairline border.
  secondary,

  /// Brand-pink label only.
  ghost,
}

enum ChummeButtonSize { sm, md, lg }

/// Pill button. Port of RN `modules/chumme-ds/components/Button.tsx`.
///
/// Disabled when [onPressed] is null (RN `disabled`): dimmed and inert.
/// [loading] shows a spinner beside the label and blocks presses without
/// dimming, so keep passing [onPressed] while loading:
///
/// ```dart
/// ChummeButton(label: 'Log in', loading: _busy, onPressed: _submit)
/// ```
///
/// Motion: press, disabled and focus come from [ChummePressable]. The spinner
/// slides in instead of popping.
class ChummeButton extends StatelessWidget {
  const ChummeButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = ChummeButtonVariant.primary,
    this.size = ChummeButtonSize.md,
    this.loading = false,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final ChummeButtonVariant variant;
  final ChummeButtonSize size;
  final bool loading;

  /// Read by screen readers instead of [label] (RN `accessibilityLabel`).
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final stateDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : ChummeMotion.state;

    final (height, paddingX, spinner, textStyle) = switch (size) {
      ChummeButtonSize.sm => (36.0, ChummeSpace.s4, 14.0, t.labelMedium!),
      ChummeButtonSize.md => (44.0, ChummeSpace.s6, 16.0, t.labelLarge!),
      ChummeButtonSize.lg => (52.0, ChummeSpace.s7, 18.0, t.titleMedium!),
    };
    final foreground = switch (variant) {
      ChummeButtonVariant.primary => c.textOnBrand,
      ChummeButtonVariant.secondary => c.textPrimary,
      ChummeButtonVariant.ghost => c.brandPrimary,
    };

    // minHeight, not a fixed height, so large system text grows the pill
    // instead of clipping the label.
    final content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: paddingX),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final text = Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textStyle.copyWith(color: foreground),
            );
            return Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _LoadingSlot(
                  visible: loading,
                  size: spinner,
                  color: foreground,
                  duration: stateDuration,
                ),
                // Flexible ellipsizes a long label, but throws in an unbounded
                // Row (two buttons side by side), so only when there's a limit.
                constraints.hasBoundedWidth ? Flexible(child: text) : text,
              ],
            );
          },
        ),
      ),
    );

    final surface = switch (variant) {
      ChummeButtonVariant.primary => DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: chumme.fills.brandBtn,
          shadows: chumme.shadows.btn,
        ),
        child: content,
      ),
      ChummeButtonVariant.secondary => ClipPath(
        clipper: const ShapeBorderClipper(shape: StadiumBorder()),
        child: BackdropFilter.grouped(
          // --blur-glass is a CSS blur radius, which is a sigma.
          filter: ImageFilter.blur(sigmaX: ChummeBlur.glass, sigmaY: ChummeBlur.glass),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              shape: StadiumBorder(side: BorderSide(color: c.hairlineLight)),
              color: c.glassSurfaceStrong,
            ),
            child: content,
          ),
        ),
      ),
      ChummeButtonVariant.ghost => content,
    };

    return ChummePressable(
      onPressed: onPressed,
      enabled: !loading,
      focusShape: const StadiumBorder(),
      semanticLabel: semanticLabel ?? label,
      semanticValue: loading ? 'Loading' : null,
      // The pill keeps RN's height; short sizes get a band up to 48dp.
      tapPadding: EdgeInsets.symmetric(
        vertical: ChummePressable.tapPaddingFor(context, Size(double.infinity, height)).top,
      ),
      child: surface,
    );
  }
}

/// The spinner plus its gap, widening in from zero so the label slides over
/// instead of jumping.
class _LoadingSlot extends StatelessWidget {
  const _LoadingSlot({
    required this.visible,
    required this.size,
    required this.color,
    required this.duration,
  });

  final bool visible;
  final double size;
  final Color color;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: visible ? 1 : 0),
      duration: duration,
      curve: ChummeMotion.stateCurve,
      builder: (context, t, child) {
        // Fully hidden: drop the spinner so it isn't ticking off-screen.
        if (t == 0) return const SizedBox.shrink();
        if (t == 1) return child!;
        return ClipRect(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: t,
            child: Opacity(opacity: t, child: child),
          ),
        );
      },
      // RN ActivityIndicator `small` is 20dp with built-in padding; Flutter's
      // ring fills its box, so a smaller box reads the same size.
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: ChummeSpace.s2),
        child: SizedBox.square(
          dimension: size,
          child: CircularProgressIndicator(strokeWidth: 2, color: color),
        ),
      ),
    );
  }
}
