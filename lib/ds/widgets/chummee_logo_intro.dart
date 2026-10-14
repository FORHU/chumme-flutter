import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Chummee logo intro using the original logo artwork (typography untouched).
///
/// Timeline (3.0 s):
///   0.00–0.90  logo is revealed left to right along its italic slant
///   0.85–1.55  a soft light glint sweeps across the logo
///   1.60–2.35  "humme" is wiped away right to left; "c" glides to center
///   2.25–2.80  "c" pops up slightly
///   2.80–3.00  hold, then [onFinished]
///
/// The widget is fully transparent outside the letters.
///
/// Assets (add to pubspec.yaml):
///   assets/logo/chummee_logo.png   full logo, transparent background
///   assets/logo/chummee_c.png      the "c" alone, same canvas as the logo
class ChummeeLogoIntro extends StatefulWidget {
  const ChummeeLogoIntro({
    super.key,
    this.width = 300,
    this.onFinished,
  });

  /// Width of the full logo in logical pixels; height follows the artwork.
  final double width;

  final VoidCallback? onFinished;

  @override
  State<ChummeeLogoIntro> createState() => _ChummeeLogoIntroState();
}

class _ChummeeLogoIntroState extends State<ChummeeLogoIntro>
    with SingleTickerProviderStateMixin {
  // Measurements of the logo PNGs, in image pixels.
  static const double _imgW = 881;
  static const double _imgH = 202;
  static const double _slant = 0.569; // italic angle: x shift per px of height
  static const double _cutX = 64.9; // where the c/h boundary meets the bottom
  static const double _cCenterX = 57; // horizontal center of the "c"
  static const double _feather = 60; // softness of the wipe edge
  static const double _glintWidth = 160;

  static const double _totalMs = 3000;

  static const _logo = AssetImage('assets/logo/chummee_logo.png');
  static const _c = AssetImage('assets/logo/chummee_c.png');

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3000),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    final reduceMotion = MediaQuery.of(context).disableAnimations;

    // Decode both images before the first frame of the animation.
    Future.wait([
      precacheImage(_logo, context),
      precacheImage(_c, context),
    ]).then((_) {
      if (!mounted) return;
      if (reduceMotion) {
        _controller.value = 1; // show the final "c"
        Future.delayed(const Duration(milliseconds: 600), _finish);
      } else {
        _controller.forward().then((_) => _finish());
      }
    });
  }

  void _finish() {
    if (mounted) widget.onFinished?.call();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // Unit vector perpendicular to the italic slant, pointing right.
  static final Offset _normal =
      const Offset(1, _slant) / math.sqrt(1 + _slant * _slant);
  static final double _cos = 1 / math.sqrt(1 + _slant * _slant);

  /// Opaque left of the slanted edge, transparent right of it.
  /// [edgePx] is where the edge meets the bottom of the logo, in image px.
  static Shader _edgeMask(Rect r, double edgePx, double scale) {
    final p0 = Offset(edgePx * scale, r.height);
    final half = _normal * (_feather * scale / 2 * _cos);
    return ui.Gradient.linear(
      p0 - half,
      p0 + half,
      const [Colors.white, Colors.transparent],
    );
  }

  /// A soft white band along the slant, centered at [centerPx].
  static Shader _glintBand(Rect r, double centerPx, double scale) {
    final p0 = Offset(centerPx * scale, r.height);
    final half = _normal * (_glintWidth * scale / 2 * _cos);
    return ui.Gradient.linear(
      p0 - half,
      p0 + half,
      const [Color(0x00FFFFFF), Color(0x73FFFFFF), Color(0x00FFFFFF)],
      const [0, 0.5, 1],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scale = widget.width / _imgW;
    final height = _imgH * scale;

    Widget image(ImageProvider provider, String key) => Image(
          key: ValueKey(key),
          image: provider,
          width: widget.width,
          height: height,
          fit: BoxFit.fill,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
        );

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final ms = _controller.value * _totalMs;

        // Progress of [ms] through the window [a, b], eased by [curve].
        double iv(double a, double b, [Curve curve = Curves.linear]) =>
            curve.transform(((ms - a) / (b - a)).clamp(0.0, 1.0));
        double lerp(double a, double b, double t) => a + (b - a) * t;

        final reveal = iv(0, 900, Curves.easeInOutCubic);
        final glint = iv(850, 1550, Curves.easeInOut);
        final collapse = iv(1600, 2350, Curves.easeInOutCubic);
        final pop = iv(2250, 2800, Curves.easeOutBack);

        // Edge positions in image px, measured along the bottom of the logo.
        final hiddenLeft = -_slant * _imgH - _feather / 2;
        final shownRight = _imgW + _feather / 2;
        final revealEdge = lerp(hiddenLeft, shownRight, reveal);
        final collapseEdge =
            lerp(shownRight, _cutX - 1 - _feather / 2, collapse);
        final glintCenter = lerp(
          -_slant * _imgH - _glintWidth / 2,
          _imgW + _glintWidth / 2,
          glint,
        );

        // Full logo, wiped away from the right during the collapse.
        Widget logo = image(_logo, 'logo');
        if (collapse > 0) {
          logo = ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => _edgeMask(r, collapseEdge, scale),
            child: logo,
          );
        }

        // The "c" sits exactly on top of the logo's own "c", so it stays
        // put while everything else is wiped away.
        Widget art = Stack(
          children: [
            if (collapse < 1) logo,
            if (collapse > 0) image(_c, 'c'),
          ],
        );

        if (glint > 0 && glint < 1) {
          art = ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (r) => _glintBand(r, glintCenter, scale),
            child: art,
          );
        }

        if (reveal < 1) {
          art = ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => _edgeMask(r, revealEdge, scale),
            child: art,
          );
        }

        final shift = (_imgW / 2 - _cCenterX) * scale * collapse;

        return SizedBox(
          width: widget.width,
          height: height,
          child: Transform.scale(
            scale: 1 + 0.35 * pop,
            child: Transform.translate(
              offset: Offset(shift, 0),
              child: art,
            ),
          ),
        );
      },
    );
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
