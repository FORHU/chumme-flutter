import 'dart:async';

import 'package:flutter/material.dart';

import '../../../ds/color_utils.dart';
import '../../../ds/tokens.dart';
import '../widgets/circle_row.dart' show formatMembers;
import 'callout_geometry.dart';
import 'callout_layout.dart' show calloutTitle;
import 'community_geo.dart';
import 'hud_text.dart';

/// One HUD callout: a ring on the Circle's coordinate, a leader line, and the
/// name on a transparent plate. Port of RN `CommunityCallout` +
/// `CalloutHeader`.
///
/// Sized to [calloutFrame]; the parent positions it so [ringOffset] lands on
/// the coordinate. Only the ring and the plate take touches, so the rest of
/// the box never swallows a map pan.
///
/// [open] is the selected Circle's plate: a larger name in the Circle's
/// colour with a glow, and a tinted backdrop that fades once it's been seen.
class CalloutPlate extends StatefulWidget {
  const CalloutPlate({
    super.key,
    required this.point,
    required this.placement,
    required this.open,
    required this.onTap,
    this.onLongPress,
    this.activity,
  });

  final CommunityPoint point;
  final CalloutPlacement placement;
  final bool open;
  final VoidCallback onTap;

  /// Delete, as RN's long-press on a Circle (the server decides who may).
  final VoidCallback? onLongPress;

  /// Ticks while the open Circle's panel is scrolled or touched; the open
  /// name re-highlights each time (RN `CalloutHeaderLive.markActive`).
  final Listenable? activity;

  static ({Size size, Offset ringAt}) frameFor(
    CommunityPoint point,
    CalloutPlacement placement, {
    required bool open,
  }) => calloutFrame(placement, calloutPlateWidth(calloutTitle(point), open: open));

  @override
  State<CalloutPlate> createState() => _CalloutPlateState();
}

// Intro timing (ms): ring pops, then the line draws, then the plate fades up.
const _ringMs = 260;
const _leadDelay = 120;
const _leadMs = 320;
const _plateDelay = _leadDelay + _leadMs - 60; // overlaps the line's last frames
const _plateMs = 260;
const _introMs = _plateDelay + _plateMs;

/// How long the open plate's backdrop holds before releasing.
const _highlightHold = Duration(milliseconds: 1400);

class _CalloutPlateState extends State<CalloutPlate> with SingleTickerProviderStateMixin {
  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _introMs),
  );
  late final _ring = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0, _ringMs / _introMs, curve: Curves.easeOutBack),
  );
  late final _lead = CurvedAnimation(
    parent: _intro,
    curve: const Interval(
      _leadDelay / _introMs,
      (_leadDelay + _leadMs) / _introMs,
      curve: Curves.easeOutCubic,
    ),
  );
  late final _plate = CurvedAnimation(
    parent: _intro,
    curve: const Interval(_plateDelay / _introMs, 1, curve: Curves.easeOutCubic),
  );

  bool _highlight = false;
  Timer? _highlightTimer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_intro.isAnimating || _intro.isCompleted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
  }

  @override
  void initState() {
    super.initState();
    widget.activity?.addListener(_onActivity);
    if (widget.open) _startHighlight();
  }

  @override
  void didUpdateWidget(CalloutPlate old) {
    super.didUpdateWidget(old);
    if (old.activity != widget.activity) {
      old.activity?.removeListener(_onActivity);
      widget.activity?.addListener(_onActivity);
    }
    if (widget.open && !old.open) _startHighlight();
    if (!widget.open && old.open) {
      _highlightTimer?.cancel();
      _highlight = false;
    }
  }

  /// From the panel, between builds: rebuild to show the highlight.
  void _onActivity() {
    if (!widget.open || !mounted) return;
    if (!_highlight) setState(() => _highlight = true);
    _startHighlight();
  }

  /// Called during init/update too, where a build follows anyway.
  void _startHighlight() {
    _highlight = true;
    _highlightTimer?.cancel();
    _highlightTimer = Timer(_highlightHold, () {
      if (mounted) setState(() => _highlight = false);
    });
  }

  @override
  void dispose() {
    widget.activity?.removeListener(_onActivity);
    _highlightTimer?.cancel();
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.open;
    final color = widget.point.color;
    final title = calloutTitle(widget.point);
    final plateWidth = calloutPlateWidth(title, open: open);
    final frame = calloutFrame(widget.placement, plateWidth);
    final footprint = calloutFootprint(widget.placement, plateWidth, (
      title: title,
      meta: null,
      open: open,
    ));
    final ringAt = frame.ringAt;
    final plateBox = footprint.plate.shift(ringAt);

    return SizedBox.fromSize(
      size: frame.size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _LeadPainter(
                  ringAt: ringAt,
                  lineEnd: ringAt + footprint.lineEnd,
                  color: color,
                  open: open,
                  ring: _ring,
                  lead: _lead,
                ),
              ),
            ),
          ),
          // The ring is also the tap target for the dot under it.
          Positioned(
            left: ringAt.dx - ringHitR,
            top: ringAt.dy - ringHitR,
            width: ringHitR * 2,
            height: ringHitR * 2,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              onLongPress: widget.onLongPress,
            ),
          ),
          Positioned.fromRect(
            rect: plateBox,
            child: AnimatedBuilder(
              animation: _plate,
              builder: (context, child) => Opacity(
                opacity: _plate.value.clamp(0.0, 1.0),
                child: Transform.translate(offset: Offset(0, 8 * (1 - _plate.value)), child: child),
              ),
              child: Semantics(
                button: true,
                expanded: open,
                label:
                    '${widget.point.category.name}, ${formatMembers(widget.point.category.membersCount)}',
                onLongPressHint: widget.onLongPress == null ? null : 'Delete',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onTap,
                  onLongPress: widget.onLongPress,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: platePadH),
                    child: Center(
                      child: _Name(title: title, color: color, open: open, highlight: _highlight),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Name extends StatelessWidget {
  const _Name({
    required this.title,
    required this.color,
    required this.open,
    required this.highlight,
  });

  final String title;
  final Color color;
  final bool open;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style:
          HudText.bold(
            open ? 16 : 12,
            open ? readableOnDark(color) : ChummeColors.textPrimary,
            tracking: open ? 1.4 : 1.1,
          ).copyWith(
            height: (open ? nameOpenLineH : nameLineH) / (open ? 16 : 12),
            shadows: open ? [Shadow(color: color, blurRadius: 10)] : null,
          ),
    );
    if (!open) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: textPadH, vertical: textPadV),
        child: text,
      );
    }
    return AnimatedContainer(
      // Fade in fast, release slowly: an ambient state decaying, not a dismissal.
      duration: Duration(milliseconds: highlight ? 240 : 360),
      curve: Curves.easeOutQuad,
      padding: const EdgeInsets.symmetric(horizontal: textPadH, vertical: textPadV),
      decoration: BoxDecoration(
        color: color.withValues(alpha: highlight ? 0.22 : 0),
        borderRadius: BorderRadius.circular(6),
      ),
      child: text,
    );
  }
}

class _LeadPainter extends CustomPainter {
  _LeadPainter({
    required this.ringAt,
    required this.lineEnd,
    required this.color,
    required this.open,
    required this.ring,
    required this.lead,
  }) : super(repaint: Listenable.merge([ring, lead]));

  final Offset ringAt;
  final Offset lineEnd;
  final Color color;
  final bool open;
  final Animation<double> ring;
  final Animation<double> lead;

  @override
  void paint(Canvas canvas, Size size) {
    // Leader line: a wide low-alpha pass for the glow, a crisp one on top.
    final end = Offset.lerp(ringAt, lineEnd, lead.value.clamp(0.0, 1.0))!;
    if (lead.value > 0) {
      canvas.drawLine(
        ringAt,
        end,
        Paint()
          ..color = color.withValues(alpha: open ? 0.32 : 0.18)
          ..strokeWidth = open ? 8 : 5
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        ringAt,
        end,
        Paint()
          ..color = color
          ..strokeWidth = open ? 2.5 : 1.5
          ..strokeCap = StrokeCap.round,
      );
    }

    // Ring: pops in from 40% with a slight overshoot.
    final t = ring.value;
    if (t <= 0) return;
    final opacity = t.clamp(0.0, 1.0);
    final r = ringR * (0.4 + 0.6 * t);
    canvas.drawCircle(
      ringAt,
      r,
      Paint()
        ..color = color.withValues(alpha: 0.9 * opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = open ? 4 : 3
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, open ? 10 : 6),
    );
    canvas.drawCircle(
      ringAt,
      r,
      Paint()
        ..color = color.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = open ? 2.5 : 1.5,
    );
    canvas.drawCircle(ringAt, open ? 4 : 2, Paint()..color = color.withValues(alpha: opacity));
  }

  @override
  bool shouldRepaint(_LeadPainter old) =>
      old.ringAt != ringAt || old.lineEnd != lineEnd || old.color != color || old.open != open;
}
