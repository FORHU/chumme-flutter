import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';

/// One tip of a tour. RN `CoachStep`.
class CoachStep {
  const CoachStep({
    required this.key,
    required this.title,
    required this.body,
    this.icon,
    this.target,
    this.radius = 16,
  });

  final String key;
  final String title;
  final String body;
  final IconData? icon;

  /// The control to spotlight, found when the step is shown so it follows the
  /// real layout. Null (or a control that isn't on screen) shows the tip
  /// centred with nothing lit.
  final GlobalKey? target;

  /// The spotlight's corner radius, capped at a pill or circle.
  final double radius;
}

/// The window-space box of [key]'s widget, or null if it isn't laid out. RN
/// `measureCoachTarget`.
Rect? coachTargetRect(GlobalKey? key) {
  final box = key?.currentContext?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  final rect = box.localToGlobal(Offset.zero) & box.size;
  return rect.isEmpty ? null : rect;
}

/// First-run coach marks. Dims the screen, cuts a rounded spotlight round one
/// control at a time (so the real control shows through) and floats a tip card
/// beside it. RN `CoachMarks`.
///
/// Resolves when the user finishes or skips.
Future<void> showCoachMarks(BuildContext context, List<CoachStep> steps) {
  if (steps.isEmpty) return Future.value();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Tutorial',
    barrierColor: ChummePalette.transparent,
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200),
    transitionBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
    pageBuilder: (_, _, _) => _CoachMarks(steps: steps),
  );
}

class _CoachMarks extends StatefulWidget {
  const _CoachMarks({required this.steps});

  final List<CoachStep> steps;

  @override
  State<_CoachMarks> createState() => _CoachMarksState();
}

class _CoachMarksState extends State<_CoachMarks> {
  /// Breathing room round the lit control.
  static const _pad = 8.0;

  /// A spotlight never shrinks below a touch target.
  static const _minSpot = 44.0;
  static const _tooltipGap = 16.0;

  /// Room a tip needs beside its spotlight; with less it floats centred.
  static const _tooltipMinSpace = 240.0;

  int _index = 0;
  Rect? _target;
  bool _measured = false;

  @override
  void initState() {
    super.initState();
    _measure();
  }

  /// Measured on every visit, so stepping Back stays accurate.
  void _measure() {
    _measured = false;
    // After this frame: the first one lays the overlay out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _target = coachTargetRect(widget.steps[_index].target);
        _measured = true;
      });
    });
  }

  void _go(int index) {
    setState(() => _index = index);
    _measure();
  }

  void _finish() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final size = MediaQuery.sizeOf(context);
    final step = widget.steps[_index];
    final isLast = _index == widget.steps.length - 1;
    // A target scrolled wholly off screen can't be pointed at.
    final target = _target;
    final onScreen = target != null && target.bottom > 0 && target.top < size.height;

    Rect? spot;
    var spotRadius = 0.0;
    if (_measured && target != null && onScreen) {
      final width = (target.width + _pad * 2).clamp(_minSpot, size.width);
      final height = (target.height + _pad * 2).clamp(_minSpot, size.height);
      final left = (target.center.dx - width / 2).clamp(0.0, size.width - width);
      final top = (target.center.dy - height / 2).clamp(0.0, size.height - height);
      spot = Rect.fromLTWH(left, top, width, height);
      spotRadius = [step.radius, width / 2, height / 2].reduce((a, b) => a < b ? a : b);
    }

    // The tip goes on the roomier side of the spotlight; with no room it is
    // centred.
    final above = spot?.top ?? 0;
    final below = spot == null ? 0.0 : size.height - spot.bottom;
    final centred = (above > below ? above : below) < _tooltipMinSpace;

    final card = Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.surfaceCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ChummePalette.pinkLegacy.withValues(alpha: 0.25)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (step.icon != null)
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ChummePalette.pinkLegacy.withValues(alpha: 0.15),
                  ),
                  child: Icon(step.icon, size: 18, color: c.brandPrimary),
                ),
              const Spacer(),
              Text(
                '${_index + 1} / ${widget.steps.length}',
                style: t.labelMedium?.copyWith(color: c.textPrimary.withValues(alpha: 0.6)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Semantics(
            header: true,
            child: Text(step.title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 6),
          Text(
            step.body,
            style: t.bodySmall?.copyWith(
              fontSize: ChummeType.bodySm,
              height: 1.5,
              color: c.textPrimary.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _TextAction(
                label: 'Skip',
                semanticLabel: 'Skip tutorial',
                dim: 0.5,
                onPressed: _finish,
              ),
              const Spacer(),
              if (_index > 0) ...[
                _TextAction(
                  label: 'Back',
                  semanticLabel: 'Previous tip',
                  dim: 0.7,
                  onPressed: () => _go(_index - 1),
                ),
                const SizedBox(width: 10),
              ],
              Semantics(
                button: true,
                label: isLast
                    ? 'Got it, close tutorial'
                    : 'Next tip, ${_index + 2} of ${widget.steps.length}',
                excludeSemantics: true,
                onTap: isLast ? _finish : () => _go(_index + 1),
                child: GestureDetector(
                  onTap: isLast ? _finish : () => _go(_index + 1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
                    decoration: BoxDecoration(
                      color: c.brandPrimary,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isLast ? 'Got it' : 'Next',
                      style: t.labelLarge?.copyWith(
                        fontSize: ChummeType.body,
                        color: c.textOnBrand,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          // Swallows touches meant for the screen behind.
          const Positioned.fill(
            child: ModalBarrier(dismissible: false, color: ChummePalette.transparent),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _SpotlightPainter(
                  spot: spot,
                  radius: spotRadius,
                  dim: ChummePalette.black.withValues(alpha: 0.8),
                  ring: c.brandPrimary,
                ),
              ),
            ),
          ),
          if (_measured)
            Positioned(
              left: 20,
              right: 20,
              top: centred ? 0 : (below >= above ? spot!.bottom + _tooltipGap : null),
              bottom: centred ? 0 : (below >= above ? null : size.height - spot!.top + _tooltipGap),
              child: centred ? Center(child: card) : card,
            ),
        ],
      ),
    );
  }
}

class _TextAction extends StatelessWidget {
  const _TextAction({
    required this.label,
    required this.semanticLabel,
    required this.dim,
    required this.onPressed,
  });

  final String label;
  final String semanticLabel;
  final double dim;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onPressed,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: ChummeType.body,
              color: c.textPrimary.withValues(alpha: dim),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dim with a rounded hole, and a glowing ring round the hole.
class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter({
    required this.spot,
    required this.radius,
    required this.dim,
    required this.ring,
  });

  final Rect? spot;
  final double radius;
  final Color dim;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Path()..addRect(Offset.zero & size);
    final hole = spot;
    if (hole == null) {
      canvas.drawPath(screen, Paint()..color = dim);
      return;
    }
    final rrect = RRect.fromRectAndRadius(hole, Radius.circular(radius));
    canvas.drawPath(
      Path.combine(PathOperation.difference, screen, Path()..addRRect(rrect)),
      Paint()..color = dim,
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = ring.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) =>
      old.spot != spot || old.radius != radius || old.dim != dim || old.ring != ring;
}
