import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';

/// Full-screen "one moment" cover for the collab flow: a pulsing pink glow, the
/// Chumme "c" breathing in the middle, three dots rippling beneath. Port of RN
/// `collab-lobby/components/LoadingScreenSplash.tsx`.
///
/// Opaque, so it also swallows taps while a room is being made. Drop it on top
/// of a screen in a [Stack].
class CollabLoadingSplash extends StatefulWidget {
  const CollabLoadingSplash({super.key});

  @override
  State<CollabLoadingSplash> createState() => _CollabLoadingSplashState();
}

class _CollabLoadingSplashState extends State<CollabLoadingSplash> with TickerProviderStateMixin {
  /// RN: 3s out, 3s back.
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );

  /// One ripple across the dots. RN: 750ms up and 750ms down, offset 200ms.
  late final AnimationController _dots = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  /// RN: in over 1s, then breathes 1 → 1.02 over 2.5s.
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2500),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Still frame for people who asked for less motion.
    if (MediaQuery.disableAnimationsOf(context)) return;
    _glow.repeat(reverse: true);
    _dots.repeat();
    _breath.repeat(reverse: true);
  }

  @override
  void dispose() {
    _glow.dispose();
    _dots.dispose();
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;

    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Loading',
      child: ExcludeSemantics(
        child: ColoredBox(
          color: c.bgApp,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedBuilder(
                animation: _glow,
                builder: (context, _) {
                  final t = Curves.easeInOut.transform(_glow.value);
                  return Opacity(
                    opacity: 0.08 + 0.07 * t,
                    child: Transform.scale(
                      scale: 1 + 0.3 * t,
                      child: _Glow(
                        size: 500,
                        colors: [c.brandPrimaryPressed, chumme.fills.brandBtn, c.pink300, c.bgApp],
                        stops: const [0, 0.4, 0.7, 1],
                        // RN stop alphas: 0.8, 0.5, 0.15, 0.
                        alphas: const [0.8, 0.5, 0.15, 0],
                      ),
                    ),
                  );
                },
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(seconds: 1),
                    curve: Curves.easeOutExpo,
                    builder: (context, enter, child) => Opacity(
                      opacity: enter,
                      child: AnimatedBuilder(
                        animation: _breath,
                        builder: (context, child) => Transform.scale(
                          scale: (0.9 + 0.1 * enter) * (1 + 0.02 * _breath.value),
                          child: child,
                        ),
                        child: child,
                      ),
                    ),
                    child: SizedBox(
                      width: 160,
                      height: 160,
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          _Glow(
                            size: 200,
                            colors: [c.brandPrimary, chumme.fills.brandBtn, c.bgApp],
                            stops: const [0, 0.4, 1],
                            alphas: const [0.7, 0.4, 0],
                          ),
                          Image.asset(
                            'assets/logo/chummee_c.png',
                            width: 160,
                            height: 160,
                            fit: BoxFit.contain,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: ChummeSpace.s8 + ChummeSpace.s2),
                  AnimatedBuilder(
                    animation: _dots,
                    builder: (context, _) => Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: ChummeSpace.s2,
                      children: [
                        for (var i = 0; i < 3; i++)
                          _Dot(wave: _wave(_dots.value, i), color: c.brandPrimary),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 0 → 1 → 0 once per cycle, each dot starting ~13% of a cycle after the
  /// last. A still frame (reduced motion) shows the resting size.
  static double _wave(double cycle, int index) {
    final phase = (cycle - index * (200 / 1500)) % 1;
    return math.sin(math.pi * phase).clamp(0, 1);
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.wave, required this.color});

  final double wave;
  final Color color;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: 0.4 + 0.6 * wave,
    child: Transform.scale(
      scale: 1 + 0.4 * wave,
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    ),
  );
}

/// A soft radial bloom: [colors] from the centre out, each at its [alphas].
class _Glow extends StatelessWidget {
  const _Glow({
    required this.size,
    required this.colors,
    required this.stops,
    required this.alphas,
  });

  final double size;
  final List<Color> colors;
  final List<double> stops;
  final List<double> alphas;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [for (var i = 0; i < colors.length; i++) colors[i].withValues(alpha: alphas[i])],
          stops: stops,
        ),
      ),
    ),
  );
}
