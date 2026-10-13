import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../chumme_theme.dart';

/// `--grad-ambient`: the app ground with two soft pink blooms, deep pink top
/// left and rose top right. Port of RN
/// `modules/chumme-ds/components/backgrounds/AmbientBackground.tsx`.
///
/// Both blooms are pink on purpose: the "no purple" rule in styles/theme.ts.
///
/// Additions over RN:
/// - The blooms ease in when the screen first appears instead of being there
///   on frame one, so a screen arrives rather than appears.
/// - [drift] slowly moves and swells them (an 18s loop) for hero screens like
///   Collaboration. Off by default: it repaints every frame, so keep it to
///   screens people sit on, not every route.
/// - Painted in its own layer, so scrolling content above never repaints it.
///
/// Wrap a screen with it, or use it alone as a [Stack] layer:
///
/// ```dart
/// ChummeAmbientBackground(child: CustomScrollView(...))
/// ```
class ChummeAmbientBackground extends StatefulWidget {
  const ChummeAmbientBackground({super.key, this.child, this.drift = false});

  final Widget? child;
  final bool drift;

  @override
  State<ChummeAmbientBackground> createState() => _ChummeAmbientBackgroundState();
}

class _ChummeAmbientBackgroundState extends State<ChummeAmbientBackground>
    with TickerProviderStateMixin {
  static const _enterDuration = Duration(milliseconds: 900);
  static const _driftPeriod = Duration(seconds: 18);

  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: _enterDuration,
  );
  late final AnimationController _drift = AnimationController(vsync: this, duration: _driftPeriod);
  late final _enterCurve = CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!_started) {
      _started = true;
      reduceMotion ? _enter.value = 1 : _enter.forward();
    }
    _syncDrift(reduceMotion);
  }

  @override
  void didUpdateWidget(ChummeAmbientBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncDrift(MediaQuery.disableAnimationsOf(context));
  }

  void _syncDrift(bool reduceMotion) {
    final run = widget.drift && !reduceMotion;
    if (run && !_drift.isAnimating) {
      _drift.repeat();
    } else if (!run && _drift.isAnimating) {
      _drift.stop();
    }
  }

  @override
  void dispose() {
    _enterCurve.dispose();
    _enter.dispose();
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final background = IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _AmbientPainter(
              ground: c.bgApp,
              pink: c.pink500,
              rose: c.brandAccent,
              enter: _enterCurve,
              drift: _drift,
            ),
          ),
        ),
      ),
    );

    final child = widget.child;
    if (child == null) return SizedBox.expand(child: background);
    return Stack(fit: StackFit.expand, children: [background, child]);
  }
}

class _AmbientPainter extends CustomPainter {
  _AmbientPainter({
    required this.ground,
    required this.pink,
    required this.rose,
    required this.enter,
    required this.drift,
  }) : super(repaint: Listenable.merge([enter, drift]));

  final Color ground;
  final Color pink;
  final Color rose;
  final Animation<double> enter;
  final Animation<double> drift;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);

    final e = enter.value;
    final a = drift.value * 2 * math.pi;
    // RN: deep pink @ (15%, -5%) r 95%, 0.22 → 0 by 0.5.
    _bloom(
      canvas,
      size,
      cx: 0.15 + 0.04 * math.sin(a),
      cy: -0.05 + 0.03 * math.cos(a),
      r: 0.95 * (0.85 + 0.15 * e) * (1 + 0.05 * math.sin(a * 2)),
      color: pink,
      alpha: 0.22 * e,
      fadeAt: 0.5,
    );
    // RN: rose @ (100%, 8%) r 85%, 0.18 → 0 by 0.55. Drifts out of phase with
    // the pink one so they never move in lockstep.
    _bloom(
      canvas,
      size,
      cx: 1.0 - 0.04 * math.sin(a + 1.3),
      cy: 0.08 + 0.03 * math.cos(a + 1.3),
      r: 0.85 * (0.85 + 0.15 * e) * (1 + 0.05 * math.cos(a * 2)),
      color: rose,
      alpha: 0.18 * e,
      fadeAt: 0.55,
    );
  }

  /// SVG's default radial gradient is in bounding-box units, so on a tall
  /// phone screen RN's blooms are tall ellipses, not circles. Scale a unit
  /// circle by the box to match.
  void _bloom(
    Canvas canvas,
    Size size, {
    required double cx,
    required double cy,
    required double r,
    required Color color,
    required double alpha,
    required double fadeAt,
  }) {
    if (alpha <= 0) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(cx * size.width, cy * size.height);
    canvas.scale(r * size.width, r * size.height);
    canvas.drawPaint(
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          1,
          [color.withValues(alpha: alpha), color.withValues(alpha: 0)],
          [0, fadeAt],
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AmbientPainter old) =>
      old.ground != ground || old.pink != pink || old.rose != rose;
}
