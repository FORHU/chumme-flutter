import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tokens.dart';

/// Chumme logo intro: the "Chorus" mark (a speech-bubble C holding a sound
/// meter) next to the "chumme" wordmark. Everything is drawn in code, so it
/// stays sharp at any size and needs no image assets.
///
/// Timeline (2.6 s):
///   0.00–0.70  the C sweeps in from its top end, mark grows slightly
///   0.55–0.85  the bubble tail pops out
///   0.70–1.50  the three sound bars grow in, one after another, and pulse
///   1.15–1.85  the mark slides left and "chumme" fades in beside it
///   1.85–2.60  hold, then [onFinished]
///
/// With reduce motion on it shows the finished lockup and calls
/// [onFinished] after a short pause. The widget is transparent outside the
/// artwork and adapts its colors to light and dark themes.
class ChummeeLogoIntro extends StatefulWidget {
  const ChummeeLogoIntro({super.key, this.width = 300, this.onFinished});

  /// Width of the full lockup (mark plus wordmark) in logical pixels;
  /// height follows from it.
  final double width;

  final VoidCallback? onFinished;

  @override
  State<ChummeeLogoIntro> createState() => _ChummeeLogoIntroState();
}

class _ChummeeLogoIntroState extends State<ChummeeLogoIntro> with SingleTickerProviderStateMixin {
  static const double _totalMs = 2600;

  // Mark box in the 100-unit design grid: x 15–80, y 15–85.
  static const double _markAspect = 65 / 70;
  static const double _gapRatio = 0.2; // gap between mark and text, × height
  static const double _fontRatio = 0.8; // wordmark size, × height

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    if (MediaQuery.of(context).disableAnimations) {
      _controller.value = 1; // show the finished lockup
      Future.delayed(const Duration(milliseconds: 600), _finish);
    } else {
      _controller.forward().then((_) => _finish());
    }
  }

  void _finish() {
    if (mounted) widget.onFinished?.call();
  }

  @override
  void dispose() {
    _controller.dispose();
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

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final ms = _controller.value * _totalMs;

        // Progress of [ms] through the window [a, b], eased by [curve].
        double iv(double a, double b, [Curve curve = Curves.linear]) =>
            curve.transform(((ms - a) / (b - a)).clamp(0.0, 1.0));

        final sweep = iv(0, 700, Curves.easeOutCubic);
        final grow = iv(0, 700, Curves.easeOutBack);
        final tail = iv(550, 850, Curves.easeOutBack);
        final bars = [
          iv(700, 1100, Curves.easeOutBack),
          iv(790, 1190, Curves.easeOutBack),
          iv(880, 1280, Curves.easeOutBack),
        ];
        final pulse = iv(1100, 1500);
        final slide = iv(1150, 1850, Curves.easeInOutCubic);
        final word = iv(1350, 1850, Curves.easeOut);

        // Two quick beats that settle, so the meter feels like it's singing.
        final beat = math.sin(pulse * 4 * math.pi) * (1 - pulse) * 0.3;

        final markLeft = (widget.width - markW) / 2 * (1 - slide);

        return SizedBox(
          width: widget.width,
          height: h,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: textLeft,
                top: 0,
                bottom: 0,
                child: Opacity(
                  opacity: word,
                  child: Transform.translate(
                    offset: Offset(-0.15 * h * (1 - word), 0),
                    child: Center(
                      child: Text(
                        'chumme',
                        style: _wordStyle(h * _fontRatio, inkColor),
                        textScaler: TextScaler.noScaling,
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: markLeft,
                top: 0,
                width: markW,
                height: h,
                child: Transform.scale(
                  scale: 0.85 + 0.15 * grow,
                  child: CustomPaint(
                    painter: _ChorusMarkPainter(
                      sweep: sweep,
                      tail: tail,
                      bars: [for (final b in bars) b * (1 + beat)],
                      cColor: cColor,
                      barColor: inkColor,
                    ),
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
          sweep: 1,
          tail: 1,
          bars: const [1, 1, 1],
          cColor: color ?? (isDark ? const Color(0xFFF28CB1) : const Color(0xFFA3245B)),
          barColor: barColor ?? theme.colorScheme.onSurface,
        ),
      ),
    );
  }
}

/// Paints the Chorus mark in its 100-unit design grid, cropped to x 15–80,
/// y 15–85 and scaled to fit [size].
class _ChorusMarkPainter extends CustomPainter {
  _ChorusMarkPainter({
    required this.sweep,
    required this.tail,
    required this.bars,
    required this.cColor,
    required this.barColor,
  });

  /// 0–1: how much of the C has been drawn.
  final double sweep;

  /// 0–1+: scale of the bubble tail (may overshoot).
  final double tail;

  /// Height factor of each sound bar (may overshoot).
  final List<double> bars;

  final Color cColor;
  final Color barColor;

  static const _deg = math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.height / 70);
    canvas.translate(-15, -15);

    // The C: an arc from the upper-right end, counterclockwise round to the
    // lower-right end (280°).
    if (sweep > 0) {
      final ring = Paint()
        ..color = cColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(50, 50), radius: 26),
        -40 * _deg,
        -280 * _deg * sweep,
        false,
        ring,
      );
    }

    // The bubble tail, scaled out from where it meets the ring.
    if (tail > 0) {
      canvas.save();
      canvas.translate(34, 68);
      canvas.scale(tail);
      canvas.translate(-34, -68);
      final path = Path()
        ..moveTo(28.5, 63)
        ..lineTo(22, 81)
        ..lineTo(41, 73.5)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..color = cColor
          ..style = PaintingStyle.fill,
      );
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

    // The sound meter: three pills centred on y = 50.
    const xs = [40.5, 47.5, 54.5];
    const heights = [12.0, 24.0, 12.0];
    final barPaint = Paint()..color = barColor;
    for (var i = 0; i < 3; i++) {
      final h = heights[i] * bars[i];
      if (h <= 0) continue;
      final hh = math.max(h, 5.0); // never shorter than a dot
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(xs[i], 50 - hh / 2, 5, hh),
          const Radius.circular(2.5),
        ),
        barPaint..color = barColor.withValues(alpha: (bars[i] * 4).clamp(0.0, 1.0)),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChorusMarkPainter old) =>
      old.sweep != sweep ||
      old.tail != tail ||
      old.cColor != cColor ||
      old.barColor != barColor ||
      !_listEquals(old.bars, bars);

  static bool _listEquals(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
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
