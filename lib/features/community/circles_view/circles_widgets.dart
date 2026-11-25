import 'package:flutter/material.dart';

import '../../../ds/tokens.dart';
import '../globe/community_geo.dart';
import '../widgets/circle_access/circle_options.dart';
import 'circles_palette.dart';
import 'circles_top_bar.dart';

/// "All" plus the busiest tags, each with its colour dot.
class CircleTagChips extends StatelessWidget {
  const CircleTagChips({
    super.key,
    required this.tags,
    required this.selected,
    required this.onSelect,
    this.counts,
    this.compact = false,
  });

  final List<String> tags;

  /// Shorter, tighter chips with their counts folded away ("See less").
  final bool compact;

  /// null is "All".
  final String? selected;
  final ValueChanged<String?> onSelect;

  /// Circles per chip (null key is "All"), shown after the label when given.
  final Map<String?, int>? counts;

  @override
  Widget build(BuildContext context) {
    final d1 = CirclesColors.of(context);
    // Same timing as the top bar, so the whole top folds as one. Starts at
    // its end value, so the first build doesn't animate.
    return TweenAnimationBuilder<double>(
      tween: Tween(end: compact ? 1.0 : 0.0),
      duration: circlesCompactTime(context),
      curve: circlesCompactCurve,
      builder: (context, t, _) {
        double mix(double expanded, double folded) => expanded + (folded - expanded) * t;
        final height = mix(34, 30);
        return SizedBox(
          height: height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: tags.length + 1,
            separatorBuilder: (_, _) => SizedBox(width: mix(8, 6)),
            itemBuilder: (context, i) {
              final tag = i == 0 ? null : tags[i - 1];
              final on = tag == selected;
              final radius = BorderRadius.circular(height / 2);
              return Material(
                color: on ? d1.text : d1.raised,
                shape: RoundedRectangleBorder(
                  borderRadius: radius,
                  side: BorderSide(color: on ? ChummePalette.transparent : d1.chipEdge),
                ),
                child: InkWell(
                  borderRadius: radius,
                  onTap: () => onSelect(tag),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: mix(14, 11)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: mix(8, 7),
                          height: mix(8, 7),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: tag == null ? (on ? d1.onText : d1.text) : tagColor(tags, tag),
                          ),
                        ),
                        SizedBox(width: mix(7, 6)),
                        Text(
                          tag ?? 'All',
                          style: TextStyle(
                            color: on ? d1.onText : d1.text,
                            fontSize: ChummeType.bodySm,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        // The count folds in from the right, fading as it goes.
                        if (counts?[tag] case final n? when t < 1)
                          ClipRect(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              widthFactor: 1 - t,
                              child: Opacity(
                                opacity: 1 - t,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 5),
                                  child: Text(
                                    '$n',
                                    style: TextStyle(
                                      color: (on ? d1.onText : d1.text).withValues(alpha: 0.6),
                                      fontSize: ChummeType.bodySm,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// Square dark button over the globe's corner.
class GlobeMapButton extends StatelessWidget {
  const GlobeMapButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final d1 = CirclesColors.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: d1.raised,
        // Light: a white square on a pale globe needs an edge and a lift.
        elevation: d1.isLight ? 2 : 0,
        shadowColor: d1.cardShadow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: d1.chipEdge),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onPressed,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 22, color: d1.text)),
        ),
      ),
    );
  }
}

/// One Circle in the "In view" row: icon and Join, name, size and place,
/// and its tag. Built only from the Circles list: a card never fetches its
/// rooms, since a row of them would fire one request per Circle (and again
/// as cards scroll back in), which the API rate-limits (429). Narrow enough that two and a bit fit across a phone, and
/// shadowed so it floats over the globe.
class GlobeCircleCard extends StatelessWidget {
  const GlobeCircleCard({
    super.key,
    required this.point,
    required this.color,
    required this.selected,
    required this.onTap,
    required this.onJoin,
    required this.onLongPress,
  });

  static const double height = 132;

  final CommunityPoint point;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onJoin;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final d1 = CirclesColors.of(context);
    final circle = point.category;
    final status = (circleTag(circle) ?? 'Community', color);
    final place = placeLabel(point);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: d1.cardShadow, blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Material(
        color: d1.raised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: selected ? color : d1.edge, width: selected ? 1.5 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: circle.emojiIcon != null
                          ? Text(
                              circle.emojiIcon!,
                              style: const TextStyle(fontSize: ChummeType.subtitle),
                            )
                          : Icon(circleIcon(circle), size: 19, color: d1.onAccent),
                    ),
                    const SizedBox(width: 8),
                    CircleVisibilityIcon(circle.visibility, color: d1.textMuted),
                    const Spacer(),
                    Material(
                      color: d1.accent,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: onJoin,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          child: Text(
                            'Join',
                            style: TextStyle(
                              color: d1.onAccent,
                              fontSize: ChummeType.bodySm,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  circle.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: d1.text,
                    fontSize: ChummeType.body,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  [compactMembers(circle.membersCount), if (place.isNotEmpty) place].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: d1.textMuted,
                    fontSize: ChummeType.caption,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 16,
                  child: Row(
                    children: [
                      if (status case (final text, final tone)) ...[
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: tone),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: d1.ink(tone),
                              fontSize: ChummeType.caption,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
