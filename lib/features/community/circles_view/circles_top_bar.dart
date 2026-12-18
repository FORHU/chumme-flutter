import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/tokens.dart';
import '../globe/community_geo.dart';
import 'circles_palette.dart';

/// How long the top of the Circles view takes to fold to, or unfold from, its
/// compact form ("See less" / "See more"). The tag chips use the same timing,
/// so the whole top moves as one.
const circlesCompactDuration = Duration(milliseconds: 360);

/// A spatial move: quick off the mark, a long soft landing, no overshoot.
const circlesCompactCurve = Curves.easeInOutCubicEmphasized;

/// [circlesCompactDuration], or none when the system asks for reduced motion.
Duration circlesCompactTime(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : circlesCompactDuration;

// Expanded geometry: a 48px row (title, create), then a full-width search pill.
const double _rowTop = 12;
const double _rowH = 48;
const double _titleH = 52;
const double _pillGap = 12;
const double _sidePad = 20;
const double _pillSidePad = 16;

/// How much shorter the top gets when folded: the search row (pill and gap)
/// goes, and the chips lose 4px (34 to 30). The globe's own buttons ride up
/// by this much, so they stay the same distance under the top.
const double circlesFoldSavings = _rowH + _pillGap + 4;

// Compact geometry: both buttons are 44px, the touch-target minimum.
const double _compactButton = 44;
const double _buttonGap = 8;

/// The top of the Circles view: the title with the community's size under it,
/// the search pill and the create button.
///
/// [compact] folds it for a clearer globe: the search pill scales down to a
/// search icon and slides in beside the create button, which shrinks with it,
/// and the height it gives up goes back to the globe.
///
/// The size comes from the Circles list; live rooms would take a request per
/// Circle, which the API rate-limits (429).
class CirclesTopBar extends StatefulWidget {
  const CirclesTopBar({
    super.key,
    required this.points,
    required this.onCreate,
    required this.onSearch,
    this.compact = false,
  });

  final List<CommunityPoint> points;
  final VoidCallback onCreate;
  final VoidCallback onSearch;
  final bool compact;

  @override
  State<CirclesTopBar> createState() => _CirclesTopBarState();
}

class _CirclesTopBarState extends State<CirclesTopBar> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: circlesCompactDuration,
    value: widget.compact ? 1 : 0,
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _controller,
    curve: circlesCompactCurve,
  );

  @override
  void didUpdateWidget(CirclesTopBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.compact == widget.compact) return;
    final target = widget.compact ? 1.0 : 0.0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = target;
    } else {
      // Reversing mid-flight picks up from where it is, so a quick second
      // tap never snaps.
      _controller.animateTo(target);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d1 = CirclesColors.of(context);
    final members = widget.points.fold(0, (sum, p) => sum + p.category.membersCount);
    final pulse =
        '${widget.points.length} ${widget.points.length == 1 ? 'circle shown' : 'circles shown'} · '
        '${compactMembers(members)}';

    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        return AnimatedBuilder(
          animation: _t,
          builder: (context, _) {
            final t = _t.value;
            double mix(double expanded, double compact) => expanded + (compact - expanded) * t;

            final button = mix(_rowH, _compactButton);
            final buttonTop = _rowTop + (_rowH - button) / 2;

            // The pill's rect, from the full-width bar to the icon button
            // beside create.
            final pillW = mix(width - _pillSidePad * 2, _compactButton);
            final pillH = mix(_rowH, _compactButton);
            final pillLeft = mix(
              _pillSidePad,
              width - _sidePad - _compactButton - _buttonGap - _compactButton,
            );
            final pillTop = mix(_rowTop + _rowH + _pillGap, buttonTop);

            return SizedBox(
              height: mix(_rowTop + _rowH + _pillGap + _rowH, _rowTop + _rowH),
              child: Stack(
                children: [
                  Positioned(
                    left: _sidePad,
                    // The title block is a little taller than the row: centred
                    // on it, and scaled down rather than overflowing at large
                    // text sizes.
                    top: _rowTop + (_rowH - _titleH) / 2,
                    height: _titleH,
                    right: mix(
                      _sidePad + _rowH + _buttonGap,
                      _sidePad + _compactButton * 2 + _buttonGap * 2,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: _Title(pulse: pulse, d1: d1),
                    ),
                  ),
                  Positioned(
                    left: pillLeft,
                    top: pillTop,
                    width: pillW,
                    height: pillH,
                    child: _SearchButton(
                      t: t,
                      labelWidth: width - _pillSidePad * 2 - 18 - 20 - 12 - 16,
                      onSearch: widget.onSearch,
                      d1: d1,
                    ),
                  ),
                  Positioned(
                    right: _sidePad,
                    top: buttonTop,
                    width: button,
                    height: button,
                    child: Tooltip(
                      message: 'Start a circle',
                      child: Material(
                        color: d1.accent,
                        borderRadius: BorderRadius.circular(mix(16, 14)),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(mix(16, 14)),
                          onTap: widget.onCreate,
                          child: Icon(
                            PhosphorIconsBold.plus,
                            size: mix(22, 20),
                            color: d1.onAccent,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.pulse, required this.d1});

  final String pulse;
  final CirclesColors d1;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Circles',
          style: TextStyle(
            color: d1.text,
            fontSize: ChummeType.displayMd,
            fontWeight: FontWeight.w800,
            height: 1.15,
          ),
        ),
        Semantics(
          liveRegion: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(shape: BoxShape.circle, color: d1.textMuted),
              ),
              const SizedBox(width: 6),
              Text(
                pulse,
                maxLines: 1,
                style: TextStyle(
                  color: d1.textMuted,
                  fontSize: ChummeType.bodySm,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The search pill at [t] = 0 and the search icon button at [t] = 1; the
/// label fades out early, so the shrinking pill never squeezes it.
class _SearchButton extends StatelessWidget {
  const _SearchButton({
    required this.t,
    required this.labelWidth,
    required this.onSearch,
    required this.d1,
  });

  final double t;

  /// Room for the label in the full-width pill; it doesn't reflow as the pill
  /// narrows, it just fades and is clipped.
  final double labelWidth;
  final VoidCallback onSearch;
  final CirclesColors d1;

  static const _label = 'Search circles, fandoms or places';
  static const _icon = 20.0;

  @override
  Widget build(BuildContext context) {
    final labelOpacity = (1 - t * 3).clamp(0.0, 1.0);
    return Semantics(
      button: true,
      label: 'Search circles',
      excludeSemantics: true,
      child: Tooltip(
        // Only the icon form needs naming; the pill says it in words.
        message: t > 0.9 ? 'Search circles' : '',
        child: Material(
          color: d1.field,
          shape: StadiumBorder(side: BorderSide(color: d1.fieldBorder)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onSearch,
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                children: [
                  Positioned(
                    // Inset 18 in the pill; centred in the 44px button.
                    left: 18 + ((_compactButton - _icon) / 2 - 18) * t,
                    top: (box.maxHeight - _icon) / 2,
                    child: Icon(
                      PhosphorIconsBold.magnifyingGlass,
                      size: _icon,
                      color: Color.lerp(d1.hint, d1.text, t),
                    ),
                  ),
                  if (labelOpacity > 0)
                    Positioned(
                      left: 18 + _icon + 12,
                      top: 0,
                      bottom: 0,
                      width: labelWidth,
                      child: Opacity(
                        opacity: labelOpacity,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: d1.hint,
                              fontSize: ChummeType.body,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
