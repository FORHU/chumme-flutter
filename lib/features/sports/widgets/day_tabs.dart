import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/fixture_format.dart';

/// Yesterday / Today / Upcoming, as a segmented pill. A highlight slides to
/// the chosen day; Today carries a live dot while anything is live.
class DayTabs extends StatelessWidget {
  const DayTabs({super.key, required this.selected, required this.onSelect, this.anyLive = false});

  final FixtureDay selected;
  final ValueChanged<FixtureDay> onSelect;
  final bool anyLive;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final days = FixtureDay.values;
    // Aligns the highlight over the chosen third: -1, 0, 1 for three days.
    final x = days.length < 2 ? 0.0 : -1 + 2 * selected.index / (days.length - 1);
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : ChummeMotion.state;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: c.bgCanvas,
          borderRadius: BorderRadius.circular(ChummeRadius.pill),
          border: Border.all(color: c.textPrimary.withValues(alpha: 0.06)),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedAlign(
                alignment: Alignment(x, 0),
                duration: duration,
                curve: ChummeMotion.stateCurve,
                child: FractionallySizedBox(
                  widthFactor: 1 / days.length,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.brandPrimary.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(ChummeRadius.pill),
                      border: Border.all(color: c.brandPrimary),
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (final day in days)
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
        child: SizedBox(
          height: 38,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 6,
            children: [
              if (live)
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(color: ChummeColors.live, shape: BoxShape.circle),
                ),
              // Flexible, so large text shortens the label instead of overflowing.
              Flexible(
                child: AnimatedDefaultTextStyle(
                  duration: ChummeMotion.state,
                  style: TextStyle(
                    fontFamily: ChummeType.family,
                    fontSize: ChummeType.bodySm,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? c.textPrimary : c.textMuted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  child: Text(label),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
