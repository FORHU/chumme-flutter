import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/tokens.dart';
import '../../globe/community_geo.dart';
import 'design01_palette.dart';

/// Big title, tagline, and the round actions on the right.
class D1Header extends StatelessWidget {
  const D1Header({super.key, required this.onSearch, required this.onCreate});

  final VoidCallback onSearch;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Circles',
                  style: TextStyle(
                    color: D1Colors.text,
                    fontSize: ChummeType.displayMd,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Find your people, anywhere',
                  style: TextStyle(
                    color: D1Colors.textMuted,
                    fontSize: ChummeType.bodySm,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          _RoundButton(
            tooltip: 'Search',
            icon: PhosphorIconsBold.magnifyingGlass,
            onPressed: onSearch,
          ),
          const SizedBox(width: 10),
          _RoundButton(
            tooltip: 'Create',
            icon: PhosphorIconsBold.plus,
            onPressed: onCreate,
            accent: true,
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.accent = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: accent ? D1Colors.accent : D1Colors.raised,
        borderRadius: BorderRadius.circular(accent ? 14 : 22),
        child: InkWell(
          borderRadius: BorderRadius.circular(accent ? 14 : 22),
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 20, color: accent ? D1Colors.onAccent : D1Colors.text),
          ),
        ),
      ),
    );
  }
}

/// "All" plus the busiest tags, each with its colour dot.
class D1TagChips extends StatelessWidget {
  const D1TagChips({
    super.key,
    required this.tags,
    required this.selected,
    required this.onSelect,
    this.counts,
  });

  final List<String> tags;

  /// null is "All".
  final String? selected;
  final ValueChanged<String?> onSelect;

  /// Circles per chip (null key is "All"), shown after the label when given.
  final Map<String?, int>? counts;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: tags.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final tag = i == 0 ? null : tags[i - 1];
          final on = tag == selected;
          return Material(
            color: on ? D1Colors.text : D1Colors.raised,
            borderRadius: BorderRadius.circular(17),
            child: InkWell(
              borderRadius: BorderRadius.circular(17),
              onTap: () => onSelect(tag),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: tag == null
                            ? (on ? D1Colors.onText : D1Colors.text)
                            : tagColor(tags, tag),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      tag ?? 'All',
                      style: TextStyle(
                        color: on ? D1Colors.onText : D1Colors.text,
                        fontSize: ChummeType.bodySm,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (counts?[tag] case final n?) ...[
                      const SizedBox(width: 5),
                      Text(
                        '$n',
                        style: TextStyle(
                          color: (on ? D1Colors.onText : D1Colors.text).withValues(alpha: 0.6),
                          fontSize: ChummeType.bodySm,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Square dark button over the globe's corner.
class D1MapButton extends StatelessWidget {
  const D1MapButton({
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
    return Tooltip(
      message: tooltip,
      child: Material(
        color: D1Colors.raised,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onPressed,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 22, color: D1Colors.text)),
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
class D1CircleCard extends StatelessWidget {
  const D1CircleCard({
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
    final circle = point.category;
    final status = (circleTag(circle) ?? 'Community', color);
    final place = placeLabel(point);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(color: ChummePalette.shadow40, blurRadius: 10, offset: Offset(0, 4)),
        ],
      ),
      child: Material(
        color: D1Colors.raised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: selected ? color : D1Colors.text.withValues(alpha: 0.06),
            width: selected ? 1.5 : 1,
          ),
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
                          : Icon(circleIcon(circle), size: 19, color: D1Colors.onAccent),
                    ),
                    const Spacer(),
                    Material(
                      color: D1Colors.accent,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: onJoin,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          child: Text(
                            'Join',
                            style: TextStyle(
                              color: D1Colors.onAccent,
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
                  style: const TextStyle(
                    color: D1Colors.text,
                    fontSize: ChummeType.body,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  [compactMembers(circle.membersCount), if (place.isNotEmpty) place].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: D1Colors.textMuted,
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
                              color: tone,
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
