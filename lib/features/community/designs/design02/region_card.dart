import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/tokens.dart';
import '../design01/design01_palette.dart';
import 'design02_widgets.dart';
import 'regions.dart';

/// One of the "Top regions": its rank, name, members, its share of everyone,
/// and what it's mostly about. Tapping flies the globe there.
///
/// Rank reads as "#1" text as well as colour, and the share as a bar plus a
/// percentage, so neither leans on colour alone. Built only from the Circles
/// list, never fetching rooms (see `D1CircleCard`).
class D2RegionCard extends StatelessWidget {
  const D2RegionCard({
    super.key,
    required this.summary,
    required this.rank,
    required this.share,
    required this.onTap,
  });

  static const double width = 188;
  static const double height = 132;

  final RegionSummary summary;

  /// 1 for the busiest.
  final int rank;

  /// Part of all members across the regions, 0–1.
  final double share;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = D2Colors.ranks[(rank - 1) % D2Colors.ranks.length];
    final circles = summary.points.length;
    final circlesLabel = '$circles ${circles == 1 ? 'circle' : 'circles'}';
    final members = compactMembers(summary.members).split(' ').first;
    final percent = (share * 100).round();
    final about = summary.topTag != null ? 'Mostly ${summary.topTag}' : null;

    return Semantics(
      button: true,
      label: [
        'Rank $rank, ${summary.region.label}',
        '$members members, $percent percent of all',
        circlesLabel,
        ?about,
      ].join(', '),
      hint: 'Shows it on the globe',
      onTap: onTap,
      excludeSemantics: true,
      // The card is a fixed size, to sit in a fixed-height row; past 110%
      // text the content would overflow it, so its text stops growing there.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.1,
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              stops: const [0, 0.6],
              colors: [
                Color.alphaBlend(color.withValues(alpha: 0.16), D2Colors.card),
                D2Colors.card,
              ],
            ),
            border: Border.all(color: D2Colors.cardBorder),
            boxShadow: const [
              BoxShadow(color: ChummePalette.shadow40, blurRadius: 10, offset: Offset(0, 4)),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                children: [
                  // A faint hemisphere in the corner: decoration only.
                  Positioned(
                    right: -14,
                    bottom: -18,
                    child: Icon(
                      PhosphorIconsFill.globeHemisphereEast,
                      size: 84,
                      color: color.withValues(alpha: 0.07),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _RankChip(rank: rank, color: color),
                            const Spacer(),
                            const Icon(
                              PhosphorIconsBold.arrowUpRight,
                              size: 16,
                              color: D1Colors.textMuted,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          summary.region.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: D1Colors.text,
                            fontSize: ChummeType.body,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: members,
                                style: const TextStyle(
                                  color: D1Colors.text,
                                  fontSize: ChummeType.title,
                                  fontWeight: FontWeight.w800,
                                  height: 1.15,
                                ),
                              ),
                              const TextSpan(
                                text: ' members',
                                style: TextStyle(
                                  color: D1Colors.textMuted,
                                  fontSize: ChummeType.bodySm,
                                  fontWeight: FontWeight.w600,
                                  height: 1.15,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        Row(
                          children: [
                            Expanded(
                              child: _ShareBar(share: share, color: color),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '$percent%',
                              style: const TextStyle(
                                color: D1Colors.textMuted,
                                fontSize: ChummeType.caption,
                                fontWeight: FontWeight.w700,
                                height: 1,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          [?about, circlesLabel].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: D1Colors.textMuted,
                            fontSize: ChummeType.bodySm,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                      ],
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

/// "#1", tinted with the rank's colour.
class _RankChip extends StatelessWidget {
  const _RankChip({required this.rank, required this.color});

  final int rank;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (rank == 1) ...[
            Icon(PhosphorIconsFill.crown, size: 11, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            '#$rank',
            style: TextStyle(
              color: color,
              fontSize: ChummeType.caption,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// The region's share of all members, as a thin bar.
class _ShareBar extends StatelessWidget {
  const _ShareBar({required this.share, required this.color});

  final double share;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        height: 5,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: D1Colors.text.withValues(alpha: 0.08))),
            FractionallySizedBox(
              widthFactor: share.clamp(0.04, 1.0),
              heightFactor: 1,
              child: ColoredBox(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
