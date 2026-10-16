import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';

/// The full-screen 3-2-1-GO. Each number springs in; after GO! it holds 600ms
/// and then [onComplete] fires. RN `CountdownOverlay`.
///
/// The host also gets a Cancel ([onCancel]) until GO!, which stops the
/// countdown for the whole room.
class CountdownOverlay extends StatefulWidget {
  const CountdownOverlay({
    super.key,
    required this.seconds,
    required this.onComplete,
    this.onCancel,
  });

  final int seconds;
  final VoidCallback onComplete;
  final VoidCallback? onCancel;

  @override
  State<CountdownOverlay> createState() => _CountdownOverlayState();
}

class _CountdownOverlayState extends State<CountdownOverlay> with SingleTickerProviderStateMixin {
  late int _count = widget.seconds;
  Timer? _timer;

  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void initState() {
    super.initState();
    _step();
  }

  /// Springs the current number in and arms the next tick.
  void _step() {
    _pop.forward(from: 0);
    _timer?.cancel();
    if (_count <= 0) {
      _timer = Timer(const Duration(milliseconds: 600), () {
        if (mounted) widget.onComplete();
      });
      return;
    }
    _timer = Timer(const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() => _count -= 1);
      _step();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final go = _count <= 0;
    final color = go ? c.brandPrimary : c.textPrimary;

    return Positioned.fill(
      // Modal: a screen reader can't reach the controls behind it. The count is
      // announced once by the screen; a live count every second is noise.
      child: BlockSemantics(
        child: ColoredBox(
          color: ChummePalette.black.withValues(alpha: 0.7),
          child: Stack(
            alignment: Alignment.center,
            children: [
              ExcludeSemantics(
                child: AnimatedBuilder(
                  animation: _pop,
                  builder: (_, child) {
                    final t = reduceMotion ? 1.0 : Curves.easeOutBack.transform(_pop.value);
                    return Opacity(
                      opacity: reduceMotion ? 1 : (_pop.value * 5).clamp(0.0, 1.0),
                      child: Transform.scale(scale: 0.5 + 0.5 * t, child: child),
                    );
                  },
                  child: Text(
                    go ? 'GO!' : '$_count',
                    style: TextStyle(
                      fontFamily: ChummeType.family,
                      fontSize: 120,
                      fontWeight: FontWeight.w800,
                      color: color,
                      decoration: TextDecoration.none,
                      shadows: [Shadow(color: c.brandPrimary, blurRadius: 30)],
                    ),
                  ),
                ),
              ),
              if (widget.onCancel != null && !go)
                Positioned(
                  bottom: 96,
                  child: ChummeButton(
                    label: 'Cancel',
                    variant: ChummeButtonVariant.secondary,
                    semanticLabel: 'Cancel countdown',
                    onPressed: widget.onCancel,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
