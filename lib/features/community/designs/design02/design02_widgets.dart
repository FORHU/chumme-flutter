import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/sheets.dart';
import '../design01/design01_palette.dart';
import 'regions.dart';

/// Design 02's own colours on top of Design 01's: a bluer violet for the
/// search pill, the region cards and the create button.
abstract final class D2Colors {
  static const field = Color(0xFF221C30);
  static const fieldBorder = Color(0xFF342C47);
  static const fieldButton = Color(0xFF342C47);
  static const card = Color(0xFF1E1A2B);
  static const cardBorder = Color(0xFF2C2640);
  static const hint = Color(0xFFB5ADC8);
  static const violet = Color(0xFF9B8AFB);
  static const onViolet = Color(0xFF15112A);

  /// Region badges by rank.
  static const ranks = [
    Color(0xFFFF5A4E), // coral
    Color(0xFFFF9F2E), // orange
    Color(0xFFFFD84A), // yellow
    Color(0xFF6EE7B7), // mint
    Color(0xFF8CD3F7), // sky
    Color(0xFFC4A7F2), // lavender
  ];
}

/// The search pill with its filter button.
class D2SearchHeader extends StatelessWidget {
  const D2SearchHeader({
    super.key,
    required this.onSearch,
    required this.onFilter,
    required this.filtered,
  });

  final VoidCallback onSearch;
  final VoidCallback onFilter;

  /// A tag filter is on: the filter button wears a dot.
  final bool filtered;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: D2Colors.field,
              shape: const StadiumBorder(side: BorderSide(color: D2Colors.fieldBorder)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onSearch,
                child: SizedBox(
                  height: 52,
                  child: Row(
                    children: [
                      const SizedBox(width: 18),
                      const Icon(PhosphorIconsBold.magnifyingGlass, size: 20, color: D2Colors.hint),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Search circles, fandoms or places',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: D2Colors.hint,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: _FilterButton(onPressed: onFilter, active: filtered),
                      ),
                    ],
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

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.onPressed, required this.active});

  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Filter',
      child: Material(
        color: D2Colors.fieldButton,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Icon(PhosphorIconsBold.funnelSimple, size: 18, color: D1Colors.text),
                if (active)
                  Positioned(
                    top: 7,
                    right: 7,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: D1Colors.accent,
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

/// The tag filter as a sheet; resolves to the picked tag, or null for "All".
/// Dismissing it resolves to [current], so nothing changes.
Future<String?> showTagFilter(
  BuildContext context, {
  required List<String> tags,
  required String? current,
}) async {
  final picked = await showChummeSheet<({String? tag})>(
    context,
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('Filter circles', style: Theme.of(context).textTheme.titleLarge),
        ),
        for (final tag in [null, ...tags])
          ListTile(
            leading: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tag == null ? D1Colors.text : tagColor(tags, tag),
              ),
            ),
            title: Text(tag ?? 'All'),
            trailing: tag == current ? const Icon(PhosphorIconsBold.check) : null,
            selected: tag == current,
            onTap: () => Navigator.of(context).pop((tag: tag)),
          ),
        const SizedBox(height: 8),
      ],
    ),
  );
  return picked == null ? current : picked.tag;
}

/// The violet "Start a circle" pill.
class D2StartCircleButton extends StatelessWidget {
  const D2StartCircleButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: D2Colors.violet,
      shape: const StadiumBorder(),
      elevation: 6,
      shadowColor: D2Colors.violet.withValues(alpha: 0.4),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(PhosphorIconsBold.plus, size: 20, color: D2Colors.onViolet),
              SizedBox(width: 12),
              Text(
                'Start a circle',
                style: TextStyle(
                  color: D2Colors.onViolet,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Top regions": where the Circles are, busiest first, shown while the
/// whole globe is in view. Tapping a region flies there.
class D2TopRegions extends StatelessWidget {
  const D2TopRegions({
    super.key,
    required this.regions,
    required this.onSelect,
    required this.bottomInset,
  });

  final List<RegionSummary> regions;
  final ValueChanged<RegionSummary> onSelect;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    // No backdrop: the cards float over the globe.
    return Padding(
      padding: EdgeInsets.only(top: 8, bottom: 16 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(
            height: 44,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Top regions',
                  style: TextStyle(
                    shadows: [Shadow(color: Color(0xCC000000), blurRadius: 8)],
                    color: D1Colors.text,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            height: D2RegionCard.height,
            child: regions.isEmpty
                ? const Center(
                    child: Text(
                      'No circles yet. Start the first one.',
                      style: TextStyle(color: D1Colors.textMuted, fontSize: 13),
                    ),
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: regions.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, i) => D2RegionCard(
                      summary: regions[i],
                      color: D2Colors.ranks[i % D2Colors.ranks.length],
                      onTap: () => onSelect(regions[i]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// A region: its members, name, and what most of its Circles are about.
/// Built only from the Circles list, never fetching rooms (see
/// `D1CircleCard`).
class D2RegionCard extends StatelessWidget {
  const D2RegionCard({super.key, required this.summary, required this.color, required this.onTap});

  static const double height = 124;

  final RegionSummary summary;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final circles = summary.points.length;
    final (subtitle, tone) = (
      summary.topTag != null
          ? 'Mostly ${summary.topTag}'
          : '$circles ${circles == 1 ? 'circle' : 'circles'}',
      D1Colors.textMuted,
    );

    return Container(
      width: 164,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: Color(0x73000000), blurRadius: 18, offset: Offset(0, 6)),
        ],
      ),
      child: Material(
        color: D2Colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: D2Colors.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                  child: Text(
                    _compact(summary.members),
                    style: const TextStyle(
                      color: D1Colors.onAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  summary.region.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: D1Colors.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: tone, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 980 → "980", 1800 → "1.8k": the members figure in a region's badge.
String _compact(int n) => compactMembers(n).split(' ').first;
