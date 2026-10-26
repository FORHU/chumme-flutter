import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/sport_models.dart';

/// "All" plus one chip per league, scrolling sideways. Hidden with fewer than
/// two leagues, where there's nothing to choose. Port of RN `LeagueFilter.tsx`.
class LeagueFilter extends StatelessWidget {
  const LeagueFilter({
    super.key,
    required this.leagues,
    required this.selectedId,
    required this.onSelect,
  });

  final List<SportLeague> leagues;

  /// Null is "All".
  final String? selectedId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    if (leagues.length < 2) return const SizedBox.shrink();
    return SizedBox(
      height: 36 + 4 + 12,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        children: [
          _LeagueChip(label: 'All', selected: selectedId == null, onTap: () => onSelect(null)),
          for (final league in leagues)
            _LeagueChip(
              label: league.shortName,
              logoUrl: league.logoUrl,
              selected: selectedId == league.id,
              onTap: () => onSelect(league.id),
            ),
        ],
      ),
    );
  }
}

class _LeagueChip extends StatelessWidget {
  const _LeagueChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.logoUrl,
  });

  final String label;
  final String? logoUrl;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final accent = c.brandPrimary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: selected,
        label: 'Show $label',
        excludeSemantics: true,
        child: Material(
          color: selected ? accent.withValues(alpha: 0.15) : c.bgCanvas,
          shape: StadiumBorder(
            side: BorderSide(color: selected ? accent : c.textPrimary.withValues(alpha: 0.07)),
          ),
          child: InkWell(
            onTap: onTap,
            customBorder: const StadiumBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  if (logoUrl != null)
                    Image.network(
                      logoUrl!,
                      width: 18,
                      height: 18,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: ChummeType.bodySm,
                      fontWeight: FontWeight.w600,
                      color: selected ? accent : c.textMuted,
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
