import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/fixture_format.dart';

/// Yesterday / Today / Upcoming, as a segmented pill. Today carries a live
/// dot while anything is live.
class DayTabs extends StatelessWidget {
  const DayTabs({
    super.key,
    required this.selected,
    required this.onSelect,
    this.anyLive = false,
  });

  final FixtureDay selected;
  final ValueChanged<FixtureDay> onSelect;
  final bool anyLive;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: c.bgCanvas,
          borderRadius: BorderRadius.circular(ChummeRadius.pill),
          border: Border.all(color: c.textPrimary.withValues(alpha: 0.06)),
        ),
        child: Row(
          children: [
            for (final day in FixtureDay.values)
              Expanded(
                child: _Tab(
                  label: day.label,
                  selected: day == selected,
                  live: anyLive && day == FixtureDay.today,
                  onTap: () => onSelect(day),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.selected,
    required this.live,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool live;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label${live ? ', matches live' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: ChummeMotion.state,
          curve: Curves.easeOutCubic,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? c.brandPrimary.withValues(alpha: 0.18) : Colors.transparent,
            borderRadius: BorderRadius.circular(ChummeRadius.pill),
            border: Border.all(color: selected ? c.brandPrimary : Colors.transparent),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              if (live)
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: ChummeColors.live,
                    shape: BoxShape.circle,
                  ),
                ),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? c.textPrimary : c.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
