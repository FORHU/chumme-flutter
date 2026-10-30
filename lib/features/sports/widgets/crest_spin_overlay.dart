import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../ds/tokens.dart';
import '../data/sport_models.dart';
import 'team_crest.dart';

/// The confirmation of a side: the club's crest, spun once in the middle of
/// the screen, held for a beat and gone. Port of RN `CrestSpinOverlay.tsx`.
///
/// It sits over the whole room rather than inside the picker because the
/// picker is a strip at the bottom, and because committing the side (which
/// [onCommit] does when the crest lands) replaces the picker with the composer.
///
/// The crest is a flat badge, so what sells it as a solid object is the pair of
/// faces: the club's mark on the front, a disc in its colour on the back,
/// swapped at the quarter turns. Without the back face the crest shows through
/// mirrored for half of every turn, which reads as a bug.
class CrestSpinOverlay extends StatefulWidget {
  const CrestSpinOverlay({
    super.key,
    required this.team,
    required this.accent,
    required this.onCommit,
    required this.onDone,
  });

  final SportTeam team;
  final Color accent;

  /// Fires when the crest lands, before it fades, so the composer is already
  /// in place behind the overlay by the time the fade uncovers it.
  final VoidCallback onCommit;

  /// Fires when there's nothing left to look at and the overlay can go.
  final VoidCallback onDone;

  @override
  State<CrestSpinOverlay> createState() => _CrestSpinOverlayState();
}

/// The crest arrives: up from small, and already turning.
const _enterMs = 220;

/// One full turn, front-loaded so it arrives rather than coasting to a stop.
const _spinMs = 620;

/// The landing beat: the crest swells as it comes back face-on.
const _popMs = 180;

/// And then it goes, uncovering the composer that replaced the picker.
const _fadeMs = 240;

/// Reduce Motion gets the same beat with none of the movement.
const _reducedHoldMs = 420;

/// How far past its own size the crest swells on landing.
const _popScale = 1.2;

/// Big enough to own the middle of a small phone, capped before the feed's
/// crests are enlarged past their own resolution and go soft.
const _crestFraction = 0.52;
const _crestMax = 220.0;

/// How dark the room goes behind the crest.
const _scrimAlpha = 0.72;

class _CrestSpinOverlayState extends State<CrestSpinOverlay> with SingleTickerProviderStateMixin {
  // Preserve: this does its own Reduce Motion variant, and the default
  // behaviour would also squash the whole beat to a twentieth of its length.
  late final _controller = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
  );

  late bool _reduced;
  late int _totalMs;
  late int _commitMs;
  bool _committed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    _reduced = MediaQuery.disableAnimationsOf(context);
    _totalMs = _reduced ? _fadeMs + _reducedHoldMs + _fadeMs : _spinMs + _popMs + _fadeMs;
    _commitMs = _reduced ? _fadeMs : _spinMs + _popMs;
    _controller
      ..duration = Duration(milliseconds: _totalMs)
      ..addListener(_maybeCommit)
      ..forward().whenComplete(_done);
  }

  void _maybeCommit() {
    if (_committed || _controller.value * _totalMs < _commitMs) return;
    _committed = true;
    widget.onCommit();
  }

  void _done() {
    if (!mounted || !_controller.isCompleted) return;
    _maybeCommit();
    widget.onDone();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Progress through the window [startMs, startMs + lengthMs], clamped.
  double _span(double ms, int startMs, int lengthMs) => ((ms - startMs) / lengthMs).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final size = math.min(MediaQuery.sizeOf(context).width * _crestFraction, _crestMax);
    // Taps are swallowed for the second this runs: the list underneath is a
    // wall of playable voice notes, and a stray tap mid-celebration would
    // start one playing out of nowhere.
    return AbsorbPointer(
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final ms = _controller.value * _totalMs;
            final double opacity;
            final double scale;
            final double turn;
            if (_reduced) {
              // You still see which crest you chose; it just doesn't move.
              opacity = _span(ms, 0, _fadeMs) - _span(ms, _fadeMs + _reducedHoldMs, _fadeMs);
              scale = 1;
              turn = 0;
            } else {
              opacity = _span(ms, 0, _enterMs) - _span(ms, _spinMs + _popMs, _fadeMs);
              // Entry, a hold while it turns, then the landing beat. Both
              // overshoot, so the turn lands with a beat instead of stopping.
              scale = ms < _spinMs
                  ? 0.6 + 0.4 * const _BackOut(1.6).transform(_span(ms, 0, _enterMs))
                  : 1 + (_popScale - 1) * const _BackOut(2.4).transform(_span(ms, _spinMs, _popMs));
              turn = Curves.easeOutCubic.transform(_span(ms, 0, _spinMs)) * 2 * math.pi;
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: ChummePalette.black.withValues(alpha: opacity * _scrimAlpha)),
                Center(
                  child: Opacity(
                    opacity: opacity,
                    child: Transform.scale(
                      scale: scale,
                      child: _Badge(
                        team: widget.team,
                        accent: widget.accent,
                        size: size,
                        turn: turn,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The crest at [turn] radians around its vertical axis, with its halo.
class _Badge extends StatelessWidget {
  const _Badge({required this.team, required this.accent, required this.size, required this.turn});

  final SportTeam team;
  final Color accent;
  final double size;
  final double turn;

  @override
  Widget build(BuildContext context) {
    final disc = DecoratedBox(
      decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
    );
    // Facing away past the quarter turns: show the back face instead, which
    // is what RN's `backfaceVisibility: 'hidden'` hands over between.
    final facing = math.cos(turn);
    // No crest in the feed for this club: the colour disc is the badge, and
    // it spins on exactly the same beat.
    final Widget face = team.logoUrl == null || facing < 0
        ? disc
        : TeamCrest(team: team, size: size);
    final rotation = Matrix4.identity()
      ..setEntry(3, 2, 1 / 900)
      ..rotateY(turn);

    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // A wash of the club's colour behind the crest, sized past it so the
          // badge reads as lit from within rather than pasted onto the dark.
          Positioned(
            left: -size * 0.25,
            top: -size * 0.25,
            width: size * 1.5,
            height: size * 1.5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.22),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned.fill(
            child: Transform(
              alignment: Alignment.center,
              transform: rotation,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  face,
                  // Edge-on is where a real badge catches no light. Without
                  // this the crest turns at a constant brightness and reads as
                  // a flipping sticker.
                  if (team.logoUrl != null)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: ChummePalette.black.withValues(alpha: (1 - facing.abs()) * 0.5),
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// RN `Easing.out(Easing.back(s))`: overshoots its mark by an amount set by
/// [s], then settles. Flutter's `easeOutBack` is fixed at one overshoot.
class _BackOut extends Curve {
  const _BackOut(this.s);

  final double s;

  @override
  double transformInternal(double t) {
    final u = 1 - t;
    return 1 - u * u * ((s + 1) * u - s);
  }
}
