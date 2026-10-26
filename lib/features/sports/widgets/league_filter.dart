import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/sheets.dart';
import '../data/sport_models.dart';

/// The header's filter button: opens [showLeagueFilter], with a dot while a
/// league is picked. Hidden with fewer than two leagues, where there's
/// nothing to choose.
class LeagueFilterButton extends StatelessWidget {
  const LeagueFilterButton({
    super.key,
    required this.leagues,
    required this.selectedId,
    required this.onSelect,
  });

  final List<SportLeague> leagues;

  /// Null is "All".
  final String? selectedId;
  final ValueChanged<String?> onSelect;

  Future<void> _open(BuildContext context) async {
    final picked = await showLeagueFilter(context, leagues: leagues, current: selectedId);
    if (picked != selectedId) onSelect(picked);
  }

  @override
  Widget build(BuildContext context) {
    if (leagues.length < 2) return const SizedBox.shrink();
    final active = selectedId != null;
    final league = leagues.where((l) => l.id == selectedId).firstOrNull;
    return IconButton(
      tooltip: league == null ? 'Filter leagues' : 'Filter leagues, showing ${league.name}',
      onPressed: () => _open(context),
      icon: Badge(
        isLabelVisible: active,
        smallSize: 7,
        backgroundColor: context.chumme.colors.brandPrimary,
        child: Icon(active ? PhosphorIconsFill.funnelSimple : PhosphorIconsRegular.funnelSimple),
      ),
    );
  }
}

/// The league filter as a sheet; resolves to the picked league id, or null
/// for "All". Dismissing it resolves to [current], so nothing changes.
Future<String?> showLeagueFilter(
  BuildContext context, {
  required List<SportLeague> leagues,
  required String? current,
}) async {
  final picked = await showChummeSheet<({String? id})>(
    context,
    maxHeightFactor: 0.7,
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('Filter leagues', style: Theme.of(context).textTheme.titleLarge),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 8),
            children: [
              _LeagueOption(
                label: 'All leagues',
                selected: current == null,
                onTap: () => Navigator.of(context).pop((id: null)),
              ),
              for (final league in leagues)
                _LeagueOption(
                  label: league.name,
                  logoUrl: league.logoUrl,
                  selected: current == league.id,
                  onTap: () => Navigator.of(context).pop((id: league.id)),
                ),
            ],
          ),
        ),
      ],
    ),
  );
  return picked == null ? current : picked.id;
}

class _LeagueOption extends StatelessWidget {
  const _LeagueOption({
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
    return ListTile(
      leading: SizedBox.square(
        dimension: 24,
        child: logoUrl == null
            ? Icon(PhosphorIconsRegular.squaresFour, size: 20, color: c.textMuted)
            : Image.network(
                logoUrl!,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    Icon(PhosphorIconsRegular.trophy, size: 20, color: c.textMuted),
              ),
      ),
      title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: selected ? Icon(PhosphorIconsBold.check, color: c.brandPrimary) : null,
      selected: selected,
      selectedColor: c.brandPrimary,
      onTap: onTap,
    );
  }
}
