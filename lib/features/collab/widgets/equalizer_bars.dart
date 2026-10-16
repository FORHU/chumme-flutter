import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';

/// Three bars that bounce: marks the row that's playing. Holds still when
/// [animate] is false (paused) or under reduced motion. RN `EqualizerBars`.
class EqualizerBars extends StatefulWidget {
  const EqualizerBars({super.key, this.animate = true, this.size = 16});

  final bool animate;
  final double size;

  @override
  State<EqualizerBars> createState() => _EqualizerBarsState();
}

class _EqualizerBarsState extends State<EqualizerBars> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(EqualizerBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final run = widget.animate && !MediaQuery.disableAnimationsOf(context);
    if (run && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!run && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.chumme.colors.brandPrimary;
    // Each bar runs at its own phase so they don't move in step.
    const phases = [0.0, 0.33, 0.66];
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final phase in phases)
                Container(
                  width: widget.size / 6,
                  height: widget.size * (0.35 + 0.65 * _wave((_controller.value + phase) % 1)),
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(1)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 0→1→0 over one cycle.
  double _wave(double t) => t < 0.5 ? t * 2 : (1 - t) * 2;
}
