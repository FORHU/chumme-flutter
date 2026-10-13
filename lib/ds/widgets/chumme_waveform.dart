import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../chumme_theme.dart';
import '../tokens.dart';

/// Equalizer bars, e.g. the trailing accent on the "My Recordings" row. Port of
/// RN `modules/chumme-ds/components/Waveform.tsx` (same bar heights).
///
/// Additions over RN:
/// - [playing] makes the bars bounce, each at its own rhythm, and settles them
///   back to the RN heights when it stops. Reduced motion keeps them still.
/// - Switching [active] fades the colour instead of snapping.
/// - [height] scales the whole thing; RN is fixed at 34.
/// - Drawn in one paint call, so bouncing never re-lays out the row it's in.
class ChummeWaveform extends StatefulWidget {
  const ChummeWaveform({
    super.key,
    this.bars = 9,
    this.active = true,
    this.playing = false,
    this.color,
    this.height = 34,
  });

  final int bars;

  /// Brand pink when true, dimmed fog when false.
  final bool active;
  final bool playing;

  /// Overrides the [active] colour.
  final Color? color;
  final double height;

  @override
  State<ChummeWaveform> createState() => _ChummeWaveformState();
}

class _ChummeWaveformState extends State<ChummeWaveform> with TickerProviderStateMixin {
  /// RN heights at its 34 height.
  static const _heights = [10.0, 18.0, 28.0, 20.0, 34.0, 16.0, 26.0, 12.0, 20.0];
  static const _barWidth = 3.0;
  static const _gap = 3.0;

  late final AnimationController _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  /// How much of the bounce shows: eases in on play, out on stop.
  late final AnimationController _amount =
      AnimationController(vsync: this, duration: ChummeMotion.state)..addStatusListener((s) {
        if (s == AnimationStatus.dismissed) _bounce.stop();
      });
  late final _amountCurve = CurvedAnimation(parent: _amount, curve: ChummeMotion.stateCurve);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ChummeWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final run = widget.playing && !MediaQuery.disableAnimationsOf(context);
    if (run) {
      if (!_bounce.isAnimating) _bounce.repeat();
      _amount.forward();
    } else if (MediaQuery.disableAnimationsOf(context)) {
      _amount.value = 0;
      _bounce.stop();
    } else {
      _amount.reverse();
    }
  }

  @override
  void dispose() {
    _amountCurve.dispose();
    _bounce.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final target = widget.color ?? (widget.active ? c.brandPrimary : c.fog700);
    final width = widget.bars * _barWidth + math.max(0, widget.bars - 1) * _gap;

    return ExcludeSemantics(
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: target.withValues(alpha: widget.active ? 1 : 0.5)),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : ChummeMotion.state,
        curve: ChummeMotion.stateCurve,
        builder: (context, color, _) => RepaintBoundary(
          child: CustomPaint(
            size: Size(width, widget.height),
            painter: _WaveformPainter(
              bars: widget.bars,
              color: color!,
              bounce: _bounce,
              amount: _amountCurve,
            ),
          ),
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.bars,
    required this.color,
    required this.bounce,
    required this.amount,
  }) : super(repaint: Listenable.merge([bounce, amount]));

  final int bars;
  final Color color;
  final Animation<double> bounce;
  final Animation<double> amount;

  @override
  void paint(Canvas canvas, Size size) {
    const heights = _ChummeWaveformState._heights;
    const w = _ChummeWaveformState._barWidth;
    const gap = _ChummeWaveformState._gap;
    final scale = size.height / 34;
    final a = amount.value;
    final t = bounce.value * 2 * math.pi;
    final paint = Paint()..color = color;

    for (var i = 0; i < bars; i++) {
      final rest = heights[i % heights.length] * scale;
      // Two sines per bar at whole-number speeds, so the 1.6s loop is seamless
      // and no two neighbours move together.
      final wave =
          0.5 +
          0.3 * math.sin(t * (1 + i % 3) + i * 1.7) +
          0.2 * math.sin(t * (2 + i % 2) + i * 0.9);
      final playingHeight = size.height * (0.2 + 0.8 * wave.clamp(0.0, 1.0));
      final h = rest + (playingHeight - rest) * a;
      final x = i * (w + gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, size.height - h, w, h), const Radius.circular(2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) => old.color != color || old.bars != bars;
}
