import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/tokens.dart';
import '../../globe/community_geo.dart';
import '../../providers/circles_providers.dart';
import '../design01/design01_palette.dart';
import '../design02/design02_widgets.dart';

/// Title with the community's size under it, and the create button. The
/// size comes from the Circles list; live rooms would take a request per
/// Circle, which the API rate-limits (429).
class D3Header extends StatelessWidget {
  const D3Header({super.key, required this.points, required this.onCreate});

  final List<CommunityPoint> points;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final members = points.fold(0, (sum, p) => sum + p.category.membersCount);
    final (pulse, tone) = (
      '${points.length} ${points.length == 1 ? 'circle' : 'circles'} · ${compactMembers(members)}',
      D1Colors.textMuted,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Circles',
                  style: TextStyle(
                    color: D1Colors.text,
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
                            if (tone == D1Colors.live)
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
              color: D1Colors.accent,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onCreate,
                child: const SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(PhosphorIconsBold.plus, size: 22, color: D1Colors.onAccent),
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
class D3SearchPill extends StatelessWidget {
  const D3SearchPill({super.key, required this.onSearch});

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Material(
        color: D2Colors.field,
        shape: const StadiumBorder(side: BorderSide(color: D2Colors.fieldBorder)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSearch,
          child: const SizedBox(
            height: 48,
            child: Row(
              children: [
                SizedBox(width: 18),
                Icon(PhosphorIconsBold.magnifyingGlass, size: 20, color: D2Colors.hint),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Search circles, fandoms or places',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: D2Colors.hint,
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
enum D3Discover { trending, regions }

/// "Trending | Regions" as a two-segment pill.
class D3DiscoverSwitch extends StatelessWidget {
  const D3DiscoverSwitch({super.key, required this.value, required this.onChanged});

  final D3Discover value;
  final ValueChanged<D3Discover> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: D2Colors.field.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: D2Colors.fieldBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (option, label, icon) in const [
            (D3Discover.trending, 'Trending', PhosphorIconsBold.fire),
            (D3Discover.regions, 'Regions', PhosphorIconsBold.globeHemisphereEast),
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
                    color: option == value ? D1Colors.accent : ChummePalette.transparent,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        icon,
                        size: 15,
                        color: option == value ? D1Colors.onAccent : D1Colors.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(
                          color: option == value ? D1Colors.onAccent : D1Colors.textMuted,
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
class D3Spotlight extends ConsumerWidget {
  const D3Spotlight({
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
    final circle = point.category;
    final rooms = ref.watch(subcategoriesProvider(circle.id)).value;
    final live = rooms?.where((r) => r.isLive).length ?? 0;
    final description = circle.description?.trim();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: D1Colors.raised,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        boxShadow: [
          const BoxShadow(color: ChummePalette.shadow50, blurRadius: 14, offset: Offset(0, 6)),
        ],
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
                    Text(
                      circle.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: D1Colors.text,
                        fontSize: ChummeType.subtitle,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [members, if (place.isNotEmpty) place].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: D1Colors.textMuted,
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
                icon: const Icon(PhosphorIconsBold.x, size: 18, color: D1Colors.textMuted),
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
                style: const TextStyle(
                  color: D1Colors.text,
                  fontSize: ChummeType.body,
                  height: 1.4,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                if (rooms != null)
                  _Stat(
                    icon: live > 0 ? PhosphorIconsFill.broadcast : PhosphorIconsBold.chatsCircle,
                    label: live > 0
                        ? '$live live now'
                        : '${rooms.length} ${rooms.length == 1 ? 'room' : 'rooms'}',
                    tone: live > 0 ? D1Colors.live : D1Colors.textMuted,
                  ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: onJoin,
                  style: FilledButton.styleFrom(
                    backgroundColor: D1Colors.accent,
                    foregroundColor: D1Colors.onAccent,
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: ChummeType.body,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: const Icon(PhosphorIconsBold.arrowRight, size: 18),
                  iconAlignment: IconAlignment.end,
                  label: const Text('Join circle'),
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
