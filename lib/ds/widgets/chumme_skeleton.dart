import 'package:flutter/material.dart';

import '../chumme_theme.dart';
import '../tokens.dart';

/// Loading placeholder that keeps the screen's shape instead of blanking out
/// behind a spinner. Pulses [child] gently; holds still under reduced motion.
/// Screen readers hear [label] once instead of the placeholder shapes.
class ChummeSkeleton extends StatefulWidget {
  const ChummeSkeleton({super.key, required this.label, required this.child});

  /// e.g. "Loading circles".
  final String label;
  final Widget child;

  @override
  State<ChummeSkeleton> createState() => _ChummeSkeletonState();
}

class _ChummeSkeletonState extends State<ChummeSkeleton> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: ChummeMotion.pulse);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.value = 0.5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    child: ExcludeSemantics(
      child: FadeTransition(
        opacity: Tween(
          begin: 0.5,
          end: 1.0,
        ).animate(CurvedAnimation(parent: _pulse, curve: ChummeMotion.pulseCurve)),
        child: widget.child,
      ),
    ),
  );
}

/// One placeholder shape inside a [ChummeSkeleton].
class ChummeSkeletonBar extends StatelessWidget {
  const ChummeSkeletonBar({super.key, this.width, required this.height, this.radius = 6});

  /// Null fills the available width.
  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: context.chumme.colors.textPrimary.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}
