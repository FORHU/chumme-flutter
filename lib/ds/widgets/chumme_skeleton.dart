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
  const ChummeSkeletonBar({super.key, this.width, this.height, this.radius = 6});

  /// Null fills the available width.
  final double? width;

  /// Null fills the available height, e.g. a grid cell.
  final double? height;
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

/// Artwork (or an avatar) and two lines of text, the shape of most rows in the
/// app. Goes inside a [ChummeSkeleton]; [ChummeListSkeleton] stacks them.
class ChummeSkeletonRow extends StatelessWidget {
  const ChummeSkeletonRow({
    super.key,
    this.index = 0,
    this.leadingSize = 48,
    this.leadingRadius = 6,
  });

  /// Varies the line widths so a list doesn't read as one repeated stamp.
  final int index;
  final double leadingSize;

  /// Half of [leadingSize] for a round avatar.
  final double leadingRadius;

  static const _widths = [0.72, 0.5, 0.64, 0.42, 0.58, 0.68];

  @override
  Widget build(BuildContext context) => Row(
    spacing: ChummeSpace.s3,
    children: [
      ChummeSkeletonBar(width: leadingSize, height: leadingSize, radius: leadingRadius),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: ChummeSpace.s2,
          children: [
            FractionallySizedBox(
              widthFactor: _widths[index % _widths.length],
              child: const ChummeSkeletonBar(height: 14),
            ),
            FractionallySizedBox(
              widthFactor: _widths[(index + 3) % _widths.length] * 0.6,
              child: const ChummeSkeletonBar(height: 11),
            ),
          ],
        ),
      ),
    ],
  );
}

/// A list of [ChummeSkeletonRow]s while a list loads. [card] puts each row on
/// the tinted, rounded card that song, room and recording lists use.
class ChummeListSkeleton extends StatelessWidget {
  const ChummeListSkeleton({
    super.key,
    required this.label,
    this.count = 6,
    this.leadingSize = 48,
    this.leadingRadius = 6,
    this.card = false,
    this.padding = EdgeInsets.zero,
    this.spacing = 0,
  });

  /// e.g. "Loading songs".
  final String label;
  final int count;
  final double leadingSize;
  final double leadingRadius;
  final bool card;
  final EdgeInsetsGeometry padding;

  /// Between rows.
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    Widget row(int i) {
      final content = ChummeSkeletonRow(
        index: i,
        leadingSize: leadingSize,
        leadingRadius: leadingRadius,
      );
      if (!card) {
        return Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: content);
      }
      return Container(
        padding: const EdgeInsets.all(ChummeSpace.s3),
        decoration: BoxDecoration(
          color: c.textPrimary.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(ChummeRadius.md),
          border: Border.all(color: c.textPrimary.withValues(alpha: 0.06)),
        ),
        child: content,
      );
    }

    return ChummeSkeleton(
      label: label,
      // Clipped rather than overflowing in a short box; sized to its rows in
      // an unbounded one, like a sheet's scrolling column.
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: padding,
        child: Column(spacing: spacing, children: [for (var i = 0; i < count; i++) row(i)]),
      ),
    );
  }
}
