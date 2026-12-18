import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../tokens.dart';

/// Chumme splash intro ("Soundwave" with a stage spotlight) for the Chorus
/// mark: a speech-bubble C holding a sound meter, next to "chumme".
///
/// A live voice level wakes up in the dark while a soft spotlight sweeps in
/// and lands on it; sound ripples radiate out and one settles into the C,
/// which draws itself with a glowing leading edge; the bubble tail flows out,
/// then the mark slides left, the light widens behind the whole lockup and
/// "chumme" comes into focus.
///
/// Intro timeline (2.6 s, then [onFinished]):
///   0–950      spotlight sweeps in from the left and lands on the mark
///   0–1200     ambient berry glow fades up behind the mark
///   0–1500     the three bars appear and bounce like a voice level, then
///              settle to their resting heights (900–1500)
///   200–1620   two sound ripples radiate out from the bars
///   700–1800   a third ripple grows to the C's radius and settles there
///   1050–1700  the C draws itself counterclockwise with a glowing head
///   1400–1800  the bubble tail flows out as the head passes it
///   1700–2200  a soft glint of light as the C closes
///   1500–2150  the mark slides left, the spotlight widens behind the lockup
///   1850–2450  "chumme" fades up, blur to sharp
///
/// After that an idle loop runs until the widget is disposed, so the splash
/// never sits still while the session loads: a faint ripple leaves the C
/// every 1.5 s, the bars sway like a quiet waveform, and the glow and the
/// spotlight breathe. It fades in from 2.3 s so the hand-off is seamless.
///
/// With reduce motion on it shows the finished lockup, still, and calls
/// [onFinished] after a short pause. Colors adapt to light and dark themes.
/// The glow, ripples and spotlight paint outside the widget's box on purpose,
/// so give it room (it is meant for a full-screen splash).
class ChummeeLogoIntro extends StatefulWidget {
  const ChummeeLogoIntro({super.key, this.width = 300, this.onFinished});

  /// Width of the full lockup (mark plus wordmark) in logical pixels;
  /// height follows from it.
  final double width;

  /// Fires once, when the intro part ends. The idle loop keeps running.
  final VoidCallback? onFinished;

  @override
  State<ChummeeLogoIntro> createState() => _ChummeeLogoIntroState();
}

class _ChummeeLogoIntroState extends State<ChummeeLogoIntro> with SingleTickerProviderStateMixin {
  // Mark box in the 100-unit design grid: x 15–80, y 15–85.
  static const double _markAspect = 65 / 70;
  static const double _gapRatio = 0.2; // gap between mark and text, × height
  static const double _fontRatio = 0.8; // wordmark size, × height

  final ValueNotifier<double> _ms = ValueNotifier<double>(0);
  Ticker? _ticker;
  bool _started = false;
  bool _finished = false;
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    if (MediaQuery.of(context).disableAnimations) {
      _still = true;
      _ms.value = _SoundwaveTimeline.intro; // the finished lockup
      Future.delayed(const Duration(milliseconds: 600), _finish);
    } else {
      _ticker = createTicker(_onTick)..start();
    }
  }

  void _onTick(Duration elapsed) {
    _ms.value = elapsed.inMicroseconds / 1000;
    if (_ms.value >= _SoundwaveTimeline.intro) _finish();
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    if (mounted) widget.onFinished?.call();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _ms.dispose();
    super.dispose();
  }

  static TextStyle _wordStyle(double fontSize, Color color) => TextStyle(
    fontFamily: ChummeType.family,
    fontWeight: FontWeight.w700,
    fontSize: fontSize,
    height: 1,
    letterSpacing: -0.02 * fontSize,
    color: color,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cColor = isDark ? const Color(0xFFF28CB1) : const Color(0xFFA3245B);
    final inkColor = theme.colorScheme.onSurface;
    const glowColor = Color(0xFFA3245B);
    final haloColor = isDark ? const Color(0xFFFFD3E2) : const Color(0xFFF28CB1);
    final coreColor = isDark ? const Color(0xFFFFF4F8) : Colors.white;
    final spotMid = isDark ? const Color(0xFFA3245B) : const Color(0xFFF28CB1);
    final spotEdge = isDark ? const Color(0xFF4A1036) : const Color(0xFFFFD3E2);

    // Text width grows linearly with font size: measure once at 100 px and
    // solve for the height that makes the whole lockup [widget.width] wide.
    final probe = TextPainter(
      text: TextSpan(text: 'chumme', style: _wordStyle(100, inkColor)),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final textPerHeight = probe.width / 100 * _fontRatio;
    probe.dispose();

    final h = widget.width / (_markAspect + _gapRatio + textPerHeight);
    final markW = h * _markAspect;
    final textLeft = markW + h * _gapRatio;

    return ValueListenableBuilder<double>(
      valueListenable: _ms,
      builder: (context, ms, _) {
        final f = _SoundwaveFrame.at(ms, still: _still);
        final markLeft = (widget.width - markW) / 2 * (1 - f.slide);
        final blur = (1 - f.word) * 0.14 * h;

        Widget word = Text(
          'chumme',
          style: _wordStyle(h * _fontRatio, inkColor),
          textScaler: TextScaler.noScaling,
          maxLines: 1,
          softWrap: false,
        );
        if (blur > 0.05) {
          word = ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: word,
          );
        }

        return SizedBox(
          width: widget.width,
          height: h,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _SoundwaveSpotlightPainter(
                    frame: f,
                    markW: markW,
                    center: cColor,
                    mid: spotMid,
                    edge: spotEdge,
                  ),
                ),
              ),
              Positioned(
                left: markLeft,
                top: 0,
                width: markW,
                height: h,
                child: CustomPaint(
                  painter: _SoundwaveMarkPainter(
                    frame: f,
                    cColor: cColor,
                    barColor: inkColor,
                    glowColor: glowColor,
                    haloColor: haloColor,
                    coreColor: coreColor,
                  ),
                ),
              ),
              Positioned(
                left: textLeft,
                top: 0,
                bottom: 0,
                child: Opacity(
                  opacity: f.word,
                  child: Transform.translate(
                    offset: Offset(0, (1 - f.word) * 0.12 * h),
                    child: Center(child: word),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Easing and timing helpers shared by the frame builder.
abstract final class _SoundwaveTimeline {
  static const double intro = 2600;
  static const double idleFrom = 2300; // idle loop starts fading in here
  static const double tau = 2 * math.pi;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double lin(double x) => x;
  static double out(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double inOut(double x) => x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double back(double x) => 1 + 2.70158 * math.pow(x - 1, 3) + 1.70158 * math.pow(x - 1, 2);

  /// Progress of [t] through the window [a, b], eased by [ease].
  static double iv(double t, double a, double b, [double Function(double) ease = lin]) =>
      ease(clamp01((t - a) / (b - a)));
}

/// One ripple ring in the 100-unit grid.
class _SoundwaveRing {
  const _SoundwaveRing(this.radius, this.opacity, this.width);
  final double radius;
  final double opacity;
  final double width;
}

/// Everything the painters and layout need at one moment [t] (ms).
class _SoundwaveFrame {
  _SoundwaveFrame._({
    required this.glow,
    required this.grow,
    required this.bars,
    required this.rings,
    required this.sweep,
    required this.head,
    required this.tail,
    required this.slide,
    required this.word,
    required this.spotSweep,
    required this.spotIn,
    required this.glint,
    required this.breathe,
  });

  factory _SoundwaveFrame.at(double t, {bool still = false}) {
    const tau = _SoundwaveTimeline.tau;
    const phases = [0.0, 2.1, 4.2];

    final ramp = still
        ? 0.0
        : _SoundwaveTimeline.iv(
            t,
            _SoundwaveTimeline.idleFrom,
            _SoundwaveTimeline.idleFrom + 500,
            _SoundwaveTimeline.inOut,
          );
    final u = t - _SoundwaveTimeline.idleFrom;
    final grow = _SoundwaveTimeline.iv(t, 0, 350, _SoundwaveTimeline.out);
    final live = 1 - _SoundwaveTimeline.iv(t, 900, 1500, _SoundwaveTimeline.inOut); // voice level
    final bars = [
      for (var i = 0; i < 3; i++)
        grow *
            (1 +
                live *
                    (0.45 * math.sin(tau * t / 420 + phases[i]) +
                        0.2 * math.sin(tau * t / 170 + 1.7 * phases[i])) +
                ramp * 0.14 * math.sin(tau * u / 1700 + i * 1.1)),
    ];

    final rings = <_SoundwaveRing>[];
    for (final start in const [200.0, 520.0]) {
      // Sound ripples radiating from the bars.
      final p = _SoundwaveTimeline.clamp01((t - start) / 1100);
      if (p > 0 && p < 1) {
        rings.add(
          _SoundwaveRing(
            10 + 38 * _SoundwaveTimeline.out(p),
            0.5 * math.pow(1 - p, 1.4) * math.min(1.0, p * 10),
            2.2 - 1.2 * p,
          ),
        );
      }
    }
    // The ripple that settles into the C.
    rings.add(
      _SoundwaveRing(
        10 + 16 * _SoundwaveTimeline.iv(t, 700, 1150, _SoundwaveTimeline.out),
        0.6 *
            _SoundwaveTimeline.iv(t, 700, 820) *
            (1 - _SoundwaveTimeline.iv(t, 1150, 1800, _SoundwaveTimeline.out)),
        2.4,
      ),
    );
    if (u > 0 && ramp > 0) {
      // Idle: a faint ripple leaves the C every 1.5 s.
      final p = (u % 1500) / 1500;
      rings.add(
        _SoundwaveRing(
          26 + 22 * _SoundwaveTimeline.out(p),
          0.32 * ramp * math.pow(1 - p, 1.6),
          3 - 2 * p,
        ),
      );
    }

    final sweep = _SoundwaveTimeline.iv(t, 1050, 1700, _SoundwaveTimeline.inOut);
    return _SoundwaveFrame._(
      glow:
          0.8 *
          _SoundwaveTimeline.iv(t, 0, 1200, _SoundwaveTimeline.out) *
          (1 + ramp * 0.18 * math.sin(tau * u / 3200)),
      grow: grow,
      bars: bars,
      rings: rings,
      sweep: sweep,
      head: sweep > 0 ? math.min(1.0, sweep * 8) * (1 - _SoundwaveTimeline.iv(t, 1600, 1900)) : 0,
      tail: _SoundwaveTimeline.iv(t, 1400, 1800, _SoundwaveTimeline.back),
      slide: _SoundwaveTimeline.iv(t, 1500, 2150, _SoundwaveTimeline.inOut),
      word: _SoundwaveTimeline.iv(t, 1850, 2450, _SoundwaveTimeline.out),
      spotSweep: _SoundwaveTimeline.iv(t, 0, 950, _SoundwaveTimeline.out),
      spotIn: _SoundwaveTimeline.iv(t, 0, 350),
      glint: t >= 1700 && !still ? math.exp(-(t - 1700) / 260) : 0,
      breathe: ramp * math.sin(tau * u / 3400),
    );
  }

  final double glow; // ambient glow strength
  final double grow; // bars appearing
  final List<double> bars; // height factor of each bar
  final List<_SoundwaveRing> rings;
  final double sweep; // 0–1 of the C drawn
  final double head; // glowing leading edge opacity
  final double tail; // tail scale (may overshoot)
  final double slide; // mark sliding left
  final double word; // wordmark reveal
  final double spotSweep; // 0–1 of the spotlight's sweep onto the mark
  final double spotIn; // spotlight fade-in
  final double glint; // soft light glint as the C closes, decays to 0
  final double breathe; // idle breathing, −1–1 (0 during the intro)
}

/// The stage spotlight: a soft elliptical pool of light that sweeps in from
/// the left onto the mark, then widens behind the whole lockup as the mark
/// slides over, and breathes while idle. Paints in lockup coordinates, well
/// outside the widget's box.
class _SoundwaveSpotlightPainter extends CustomPainter {
  _SoundwaveSpotlightPainter({
    required this.frame,
    required this.markW,
    required this.center,
    required this.mid,
    required this.edge,
  });

  final _SoundwaveFrame frame;
  final double markW;
  final Color center;
  final Color mid;
  final Color edge;

  static double _lerp(double a, double b, double p) => a + (b - a) * p;

  @override
  void paint(Canvas canvas, Size size) {
    final f = frame;
    final width = size.width;
    final h = size.height;
    // Where the C's centre sits while the mark is centred (grid x 50).
    final landX = (width - markW) / 2 + 35 * h / 70;

    final spotX = _lerp(-0.75 * width, landX, f.spotSweep);
    final x = _lerp(spotX, width / 2, f.slide);
    final r = _lerp(1.35 * h, 0.78 * width, f.slide) * (1 + 0.035 * f.breathe);
    final a = (_lerp(0.42, 0.3, f.slide) * f.spotIn + 0.16 * f.glint + 0.06 * f.breathe).clamp(
      0.0,
      1.0,
    );
    if (a <= 0) return;

    canvas.save();
    canvas.translate(x, h / 2);
    canvas.scale(1, 0.72);
    final rect = Rect.fromCircle(center: Offset.zero, radius: r);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            center.withValues(alpha: a),
            mid.withValues(alpha: a * 0.5),
            edge.withValues(alpha: 0),
          ],
          stops: const [0, 0.42, 1],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SoundwaveSpotlightPainter old) =>
      !identical(old.frame, frame) ||
      old.markW != markW ||
      old.center != center ||
      old.mid != mid ||
      old.edge != edge;
}

/// Paints the mark, its glow and ripples in the 100-unit grid, cropped to
/// x 15–80, y 15–85 and scaled to fit the size. Ripples and glow spill
/// outside the box on purpose.
class _SoundwaveMarkPainter extends CustomPainter {
  _SoundwaveMarkPainter({
    required this.frame,
    required this.cColor,
    required this.barColor,
    required this.glowColor,
    required this.haloColor,
    required this.coreColor,
  });

  final _SoundwaveFrame frame;
  final Color cColor;
  final Color barColor;
  final Color glowColor;
  final Color haloColor;
  final Color coreColor;

  static const _deg = math.pi / 180;
  static const _center = Offset(50, 50);

  @override
  void paint(Canvas canvas, Size size) {
    final f = frame;
    canvas.save();
    canvas.scale(size.height / 70);
    canvas.translate(-15, -15);

    // Slow ambient glow behind the mark.
    final g = f.glow.clamp(0.0, 1.0);
    if (g > 0) {
      final rect = Rect.fromCircle(center: _center, radius: 62);
      canvas.drawCircle(
        _center,
        62,
        Paint()
          ..shader = RadialGradient(
            colors: [
              glowColor.withValues(alpha: 0.55 * g),
              glowColor.withValues(alpha: 0.2 * g),
              glowColor.withValues(alpha: 0),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(rect),
      );
    }

    // Sound ripples.
    for (final r in f.rings) {
      if (r.opacity <= 0) continue;
      canvas.drawCircle(
        _center,
        r.radius,
        Paint()
          ..color = cColor.withValues(alpha: r.opacity.clamp(0.0, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeWidth = r.width,
      );
    }

    // The C: from the upper-right end, counterclockwise round 280°.
    if (f.sweep > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: _center, radius: 26),
        -40 * _deg,
        -280 * _deg * f.sweep,
        false,
        Paint()
          ..color = cColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 13
          ..strokeCap = StrokeCap.round,
      );
    }

    // The bubble tail, flowing out from where it meets the ring.
    if (f.tail > 0) {
      canvas.save();
      canvas.translate(34, 68);
      canvas.scale(f.tail);
      canvas.translate(-34, -68);
      final path = Path()
        ..moveTo(28.5, 63)
        ..lineTo(22, 81)
        ..lineTo(41, 73.5)
        ..close();
      canvas.drawPath(path, Paint()..color = cColor);
      canvas.drawPath(
        path,
        Paint()
          ..color = cColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.restore();
    }

    // Glowing leading edge of the C.
    if (f.head > 0) {
      final a = (-40 - 280 * f.sweep) * _deg;
      final p = Offset(50 + 26 * math.cos(a), 50 + 26 * math.sin(a));
      canvas.drawCircle(
        p,
        8.5,
        Paint()
          ..color = haloColor.withValues(alpha: f.head)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.drawCircle(p, 4, Paint()..color = coreColor.withValues(alpha: f.head));
    }

    // The sound meter: three pills centred on y = 50.
    const xs = [40.5, 47.5, 54.5];
    const heights = [12.0, 24.0, 12.0];
    if (f.grow > 0) {
      final barPaint = Paint()..color = barColor.withValues(alpha: math.min(1.0, f.grow * 4));
      for (var i = 0; i < 3; i++) {
        final hh = math.max(heights[i] * f.bars[i], 5.0); // never shorter than a dot
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(xs[i], 50 - hh / 2, 5, hh),
            const Radius.circular(2.5),
          ),
          barPaint,
        );
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_SoundwaveMarkPainter old) =>
      !identical(old.frame, frame) ||
      old.cColor != cColor ||
      old.barColor != barColor ||
      old.glowColor != glowColor ||
      old.haloColor != haloColor ||
      old.coreColor != coreColor;
}

/// The finished Chorus mark on its own (no wordmark, no animation), [size]
/// tall. Colors follow the theme unless given.
class ChummeMark extends StatelessWidget {
  const ChummeMark({super.key, this.size = 48, this.color, this.barColor});

  final double size;

  /// The C and its tail. Defaults to pink on dark themes, berry on light.
  final Color? color;

  /// The sound bars. Defaults to the theme's onSurface.
  final Color? barColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return SizedBox(
      width: size * _ChummeeLogoIntroState._markAspect,
      height: size,
      child: CustomPaint(
        painter: _ChorusMarkPainter(
          cColor: color ?? (isDark ? const Color(0xFFF28CB1) : const Color(0xFFA3245B)),
          barColor: barColor ?? theme.colorScheme.onSurface,
        ),
      ),
    );
  }
}

/// Paints the still Chorus mark in its 100-unit design grid, cropped to
/// x 15–80, y 15–85 and scaled to fit [size].
class _ChorusMarkPainter extends CustomPainter {
  _ChorusMarkPainter({required this.cColor, required this.barColor});

  final Color cColor;
  final Color barColor;

  static const _deg = math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.height / 70);
    canvas.translate(-15, -15);

    canvas.drawArc(
      Rect.fromCircle(center: const Offset(50, 50), radius: 26),
      -40 * _deg,
      -280 * _deg,
      false,
      Paint()
        ..color = cColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..strokeCap = StrokeCap.round,
    );

    final tail = Path()
      ..moveTo(28.5, 63)
      ..lineTo(22, 81)
      ..lineTo(41, 73.5)
      ..close();
    canvas.drawPath(tail, Paint()..color = cColor);
    canvas.drawPath(
      tail,
      Paint()
        ..color = cColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );

    const xs = [40.5, 47.5, 54.5];
    const heights = [12.0, 24.0, 12.0];
    final barPaint = Paint()..color = barColor;
    for (var i = 0; i < 3; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(xs[i], 50 - heights[i] / 2, 5, heights[i]),
          const Radius.circular(2.5),
        ),
        barPaint,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChorusMarkPainter old) => old.cColor != cColor || old.barColor != barColor;
}

/// Full-screen intro with the logo centered.
/// Pass `backgroundColor: Colors.transparent` to show whatever is behind it.
class ChummeeIntroScreen extends StatelessWidget {
  const ChummeeIntroScreen({
    super.key,
    required this.onFinished,
    this.backgroundColor = Colors.black,
  });

  final VoidCallback onFinished;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      body: Center(child: ChummeeLogoIntro(onFinished: onFinished)),
    );
  }
}

// Usage:
//
// home: Builder(
//   builder: (context) => ChummeeIntroScreen(
//     onFinished: () => Navigator.of(context).pushReplacement(
//       MaterialPageRoute(builder: (_) => const HomeScreen()),
//     ),
//   ),
// ),
