import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../chumme_theme.dart';

/// Small 4-point sparkle star. Use sparingly (1–2 per screen) near fandom
/// moments. Port of RN `modules/chumme-ds/components/Sparkle.tsx`.
///
/// Changes from RN:
/// - Centred in its box. RN's path sits in the top two-thirds of the 24 box
///   (y 0–16), so it floats above the text it's placed beside.
/// - A faint glow behind the star, so it reads as light rather than a flat
///   shape.
/// - [twinkle] (on by default): every few seconds it brightens, swells and
///   turns a little, then rests. Mostly still, so 1–2 on a screen never
///   compete with content. Reduced motion holds it still.
class ChummeSparkle extends StatefulWidget {
  const ChummeSparkle({super.key, this.size = 16, this.color, this.twinkle = true});

  final double size;

  /// Defaults to `pink300`, like RN.
  final Color? color;
  final bool twinkle;

  @override
  State<ChummeSparkle> createState() => _ChummeSparkleState();
}

class _ChummeSparkleState extends State<ChummeSparkle> with SingleTickerProviderStateMixin {
  // 0.7s of twinkle, then rest, per loop.
  static const _period = Duration(milliseconds: 3200);
  static const _active = 700 / 3200;

  late final AnimationController _loop = AnimationController(vsync: this, duration: _period);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ChummeSparkle oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final run = widget.twinkle && !MediaQuery.disableAnimationsOf(context);
    if (run && !_loop.isAnimating) {
      _loop.repeat();
    } else if (!run && _loop.isAnimating) {
      _loop.stop();
      _loop.value = 0;
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? context.chumme.colors.pink300;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _SparklePainter(color: color, loop: _loop),
        ),
      ),
    );
  }
}

class _SparklePainter extends CustomPainter {
  _SparklePainter({required this.color, required this.loop}) : super(repaint: loop);

  final Color color;
  final Animation<double> loop;

  // RN's path, 24 box: M12 0c.7 5.6 1.9 8 6 8-4.1 0-5.3 2.4-6 8-.7-5.6-1.9-8-6-8
  // 4.1 0 5.3-2.4 6-8z — shifted down 4 so its centre (12, 8) lands on (12, 12).
  static final Path _star = Path()
    ..moveTo(12, 4)
    ..cubicTo(12.7, 9.6, 13.9, 12, 18, 12)
    ..cubicTo(13.9, 12, 12.7, 14.4, 12, 20)
    ..cubicTo(11.3, 14.4, 10.1, 12, 6, 12)
    ..cubicTo(10.1, 12, 11.3, 9.6, 12, 4)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    // 0 → 1 → 0 over the active slice of the loop, then 0 while resting.
    final phase = loop.value / _ChummeSparkleState._active;
    final t = phase >= 1 ? 0.0 : math.sin(phase * math.pi);

    final s = size.shortestSide / 24;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(t * math.pi / 12); // up to 15°
    canvas.scale(s * (1 + 0.18 * t));
    canvas.translate(-12, -12);

    canvas.drawPath(
      _star,
      Paint()
        ..color = color.withValues(alpha: 0.35 + 0.35 * t)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.6 + 1.2 * t),
    );
    canvas.drawPath(_star, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.color != color;
}
