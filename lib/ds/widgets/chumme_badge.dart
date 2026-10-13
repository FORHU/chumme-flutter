import 'package:flutter/material.dart';

import '../chumme_theme.dart';
import '../tokens.dart';

enum ChummeBadgeTone {
  brand,

  /// Ember, with a pulsing dot.
  live,
  neutral,

  /// Coloured per artist; pass [ChummeBadge.biasColor].
  bias,
}

/// Pill badge. Port of RN `modules/chumme-ds/components/Badge.tsx`.
///
/// Additions over RN:
/// - [ChummeBadgeTone.live] leads with a pulsing ember dot, the usual "on air"
///   cue, so live reads at a glance and not only by colour. Reduced motion
///   holds the dot still.
/// - A changing [label] ("Live · 128" → "Live · 131") cross-fades and the pill
///   eases to its new width instead of jumping.
/// - [icon] sits before the label in the label colour (RN's `gap: 4` was for
///   this).
class ChummeBadge extends StatelessWidget {
  const ChummeBadge({
    super.key,
    required this.label,
    this.tone = ChummeBadgeTone.brand,
    this.biasColor,
    this.icon,
  });

  /// Shown upper-cased, like RN.
  final String label;
  final ChummeBadgeTone tone;

  /// Accent for [ChummeBadgeTone.bias]. Defaults to `biasViolet`.
  final Color? biasColor;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : ChummeMotion.state;
    final bias = biasColor ?? c.biasViolet;

    final (Color background, Color foreground, Color? border) = switch (tone) {
      ChummeBadgeTone.brand => (c.pink500.withValues(alpha: 0.16), c.pink300, null),
      ChummeBadgeTone.live => (c.accentEmber.withValues(alpha: 0.16), c.accentEmber, null),
      ChummeBadgeTone.neutral => (c.surfaceCardHover, c.textSecondary, null),
      // RN appends hex alpha 29 and 55 to the bias colour.
      ChummeBadgeTone.bias => (
        bias.withValues(alpha: 0x29 / 0xFF),
        bias,
        bias.withValues(alpha: 0x55 / 0xFF),
      ),
    };

    final text = Text(
      label.toUpperCase(),
      key: ValueKey(label),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelSmall!.copyWith(color: foreground),
    );

    return AnimatedContainer(
      duration: duration,
      curve: ChummeMotion.stateCurve,
      padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s1, horizontal: ChummeSpace.s3),
      decoration: ShapeDecoration(
        shape: StadiumBorder(side: border == null ? BorderSide.none : BorderSide(color: border)),
        color: background,
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: foreground, size: ChummeType.caption + 1),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (tone == ChummeBadgeTone.live) ...[
              _LiveDot(color: foreground),
              const SizedBox(width: ChummeSpace.s1 + 2),
            ],
            if (icon != null) ...[icon!, const SizedBox(width: ChummeSpace.s1)],
            Flexible(
              child: AnimatedSize(
                duration: duration,
                curve: ChummeMotion.stateCurve,
                alignment: AlignmentDirectional.centerStart,
                child: AnimatedSwitcher(
                  duration: duration,
                  switchInCurve: ChummeMotion.stateCurve,
                  switchOutCurve: ChummeMotion.stateCurve,
                  // Stack the old and new label left-aligned so the
                  // cross-fade doesn't shift sideways.
                  layoutBuilder: (current, previous) => Stack(
                    alignment: AlignmentDirectional.centerStart,
                    children: [...previous, ?current],
                  ),
                  child: text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 6dp dot whose halo swells and fades on a loop.
class _LiveDot extends StatefulWidget {
  const _LiveDot({required this.color});

  final Color color;

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: ChummeMotion.pulse * 2,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
      _pulse.value = 0;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const dot = 6.0;
    return SizedBox.square(
      dimension: dot,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          final t = ChummeMotion.pulseCurve.transform(_pulse.value);
          return CustomPaint(painter: _DotPainter(widget.color, t));
        },
      ),
    );
  }
}

class _DotPainter extends CustomPainter {
  _DotPainter(this.color, this.t);

  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    // Halo grows to 2.2× and fades out; painted outside the box, so the dot's
    // layout stays 6dp and the badge never resizes.
    if (t > 0) {
      canvas.drawCircle(
        center,
        r * (1 + 1.2 * t),
        Paint()..color = color.withValues(alpha: 0.45 * (1 - t)),
      );
    }
    canvas.drawCircle(center, r, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_DotPainter old) => old.t != t || old.color != color;
}
