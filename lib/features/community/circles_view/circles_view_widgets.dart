import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/auth/auth_session.dart';
import '../../../ds/tokens.dart';
import '../data/circle_drafts.dart';
import '../globe/community_geo.dart';
import '../providers/circles_providers.dart';
import '../widgets/circle_access/circle_options.dart';
import 'circles_palette.dart';

/// Title with the community's size under it, and the create button. The
/// size comes from the Circles list; live rooms would take a request per
/// Circle, which the API rate-limits (429).
class CirclesHeader extends StatelessWidget {
  const CirclesHeader({super.key, required this.points, required this.onCreate});

  final List<CommunityPoint> points;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final d1 = CirclesColors.of(context);
    final members = points.fold(0, (sum, p) => sum + p.category.membersCount);
    final (pulse, tone) = (
      '${points.length} ${points.length == 1 ? 'circle' : 'circles'} · ${compactMembers(members)}',
      d1.textMuted,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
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
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tone,
                          boxShadow: [
                            if (tone == d1.live)
                              BoxShadow(color: tone.withValues(alpha: 0.3), blurRadius: 3),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        pulse,
                        style: TextStyle(
                          color: tone,
                          fontSize: ChummeType.bodySm,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Tooltip(
            message: 'Start a circle',
            child: Material(
              color: d1.accent,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onCreate,
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(PhosphorIconsBold.plus, size: 22, color: d1.onAccent),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The search pill: opens the circle search.
class CirclesSearchPill extends StatelessWidget {
  const CirclesSearchPill({super.key, required this.onSearch});

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final d1 = CirclesColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Material(
        color: d1.field,
        shape: StadiumBorder(side: BorderSide(color: d1.fieldBorder)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSearch,
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                const SizedBox(width: 18),
                Icon(PhosphorIconsBold.magnifyingGlass, size: 20, color: d1.hint),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Search circles, fandoms or places',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: d1.hint,
                      fontSize: ChummeType.body,
                      fontWeight: FontWeight.w600,
                    ),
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

/// What the zoomed-out globe's bottom shows.
enum CirclesDiscover { trending, regions }

/// "Trending | Regions" as a two-segment pill.
class CirclesDiscoverSwitch extends StatelessWidget {
  const CirclesDiscoverSwitch({super.key, required this.value, required this.onChanged});

  final CirclesDiscover value;
  final ValueChanged<CirclesDiscover> onChanged;

  @override
  Widget build(BuildContext context) {
    final d1 = CirclesColors.of(context);
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: d1.field.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: d1.fieldBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (option, label, icon) in const [
            (CirclesDiscover.trending, 'Trending', PhosphorIconsBold.fire),
            (CirclesDiscover.regions, 'Regions', PhosphorIconsBold.globeHemisphereEast),
          ])
            Semantics(
              button: true,
              selected: option == value,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(option),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: option == value ? d1.accent : ChummePalette.transparent,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      Icon(icon, size: 15, color: option == value ? d1.onAccent : d1.textMuted),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(
                          color: option == value ? d1.onAccent : d1.textMuted,
                          fontSize: ChummeType.bodySm,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The picked Circle, large: who it is, how alive it is, and one clear
/// action. Replaces the card row while something is picked.
class CirclesSpotlight extends ConsumerWidget {
  const CirclesSpotlight({
    super.key,
    required this.point,
    required this.color,
    required this.icon,
    required this.place,
    required this.members,
    required this.onJoin,
    required this.onClose,
  });

  final CommunityPoint point;
  final Color color;
  final Widget icon;
  final String place;
  final String members;
  final VoidCallback onJoin;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d1 = CirclesColors.of(context);
    final circle = point.category;
    final rooms = ref.watch(subcategoriesProvider(circle.id)).value;
    final live = rooms?.any((r) => r.isLive) ?? false;
    final description = circle.description?.trim();
    final locked =
        circle.visibility == CircleVisibility.private &&
        !circle.canEnter(ref.watch(currentUserProvider.select((u) => u?.id)));

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: d1.raised,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        boxShadow: [BoxShadow(color: d1.cardShadow, blurRadius: 14, offset: const Offset(0, 6))],
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
                child: icon,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      spacing: 6,
                      children: [
                        Flexible(
                          child: Text(
                            circle.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: d1.text,
                              fontSize: ChummeType.subtitle,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        CircleVisibilityIcon(circle.visibility, size: 16, color: d1.textMuted),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [members, if (place.isNotEmpty) place].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: d1.textMuted,
                        fontSize: ChummeType.bodySm,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: Icon(PhosphorIconsBold.x, size: 18, color: d1.textMuted),
              ),
            ],
          ),
          if (description != null && description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: d1.text, fontSize: ChummeType.body, height: 1.4),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                if (live)
                  _Stat(icon: PhosphorIconsFill.broadcast, label: 'Live now', tone: d1.live),
                const Spacer(),
                FilledButton.icon(
                  onPressed: onJoin,
                  style: FilledButton.styleFrom(
                    backgroundColor: d1.accent,
                    foregroundColor: d1.onAccent,
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: ChummeType.body,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: Icon(
                    locked ? PhosphorIconsBold.lockSimple : PhosphorIconsBold.arrowRight,
                    size: 18,
                  ),
                  iconAlignment: IconAlignment.end,
                  label: Text(locked ? 'Enter code' : 'Join circle'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.label, required this.tone});

  final IconData icon;
  final String label;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: tone),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(color: tone, fontSize: ChummeType.bodySm, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}
