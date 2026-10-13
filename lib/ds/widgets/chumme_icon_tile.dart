import 'package:flutter/material.dart';

import '../chumme_theme.dart';
import '../tokens.dart';

/// The system's strongest recurring motif: a rounded-square brand tile with a
/// centred white icon. Port of RN `modules/chumme-ds/components/IconTile.tsx`.
///
/// Flat by default, like RN. [live] switches to the brand-icon gradient and
/// gloss, which RN keeps for live singing moments, and breathes the glow so
/// the tile reads as "happening now". Reduced motion holds the glow still.
///
/// [icon] picks up a white colour and a size proportional to the tile from
/// [IconTheme]. Decorative unless [semanticLabel] is set, since a tile almost
/// always sits beside a text label that already says the same thing.
class ChummeIconTile extends StatefulWidget {
  const ChummeIconTile({
    super.key,
    required this.icon,
    this.size = 64,
    this.live = false,
    this.semanticLabel,
  });

  final Widget icon;
  final double size;
  final bool live;
  final String? semanticLabel;

  @override
  State<ChummeIconTile> createState() => _ChummeIconTileState();
}

class _ChummeIconTileState extends State<ChummeIconTile> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: ChummeMotion.pulse,
  );
  late final CurvedAnimation _pulseCurve = CurvedAnimation(
    parent: _pulse,
    curve: ChummeMotion.pulseCurve,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(ChummeIconTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  void _syncPulse() {
    final run = widget.live && !MediaQuery.disableAnimationsOf(context);
    if (run && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!run && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulseCurve.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final size = widget.size;
    // RN uses 18 at every size, which goes boxy on big tiles and blobby on
    // small ones. 18 at the default 64 keeps the squircle the same shape.
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ChummeRadius.iconTile * size / 64),
    );

    final face = IconTheme.merge(
      // 22 on 52 and 26 on 64 in RN.
      data: IconThemeData(color: chumme.colors.textOnBrand, size: size * 0.42),
      child: Center(child: widget.icon),
    );

    final tile = AnimatedBuilder(
      animation: _pulseCurve,
      builder: (context, child) => DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          color: widget.live ? null : chumme.fills.brandIcon,
          gradient: widget.live ? chumme.gradients.brandIcon : null,
          shadows: widget.live
              ? _breathe(chumme.shadows.iconTile, _pulseCurve.value)
              : chumme.shadows.iconTile,
        ),
        child: child,
      ),
      child: widget.live
          ? DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: ShapeDecoration(shape: shape, gradient: chumme.gradients.iconTileGloss),
              child: face,
            )
          : face,
    );

    final sized = SizedBox.square(dimension: size, child: tile);
    if (widget.semanticLabel == null) return ExcludeSemantics(child: sized);
    return Semantics(
      image: true,
      label: widget.semanticLabel,
      excludeSemantics: true,
      child: sized,
    );
  }
}

/// The resting glow at t = 0, roughly doubled and spread at t = 1.
List<BoxShadow> _breathe(List<BoxShadow> base, double t) => [
  for (final s in base)
    s.copyWith(
      color: s.color.withValues(alpha: s.color.a * (1 + t)),
      blurRadius: s.blurRadius * (1 + 0.8 * t),
    ),
];
