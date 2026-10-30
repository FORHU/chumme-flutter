import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/sport_models.dart';
import 'team_crest.dart';

/// "Who are you cheering for?" with a card per club. Port of RN
/// `SidePicker.tsx`.
///
/// It takes the composer's place rather than floating over it: there's
/// nothing to send until you've picked a side. The answer is celebrated by
/// `CrestSpinOverlay`, so all this does on a tap is dissolve.
class SidePicker extends StatelessWidget {
  const SidePicker({super.key, required this.teams, required this.onChoose, this.picking = false});

  /// Shorter than the spin it hands over to: the question's been answered, so
  /// the panel should already be leaving while the crest is still turning.
  static const dismiss = Duration(milliseconds: 220);

  final List<({SportTeam team, Color accent})> teams;

  /// Fires on tap, not on commit: the tap starts the spin, and the room only
  /// writes the side down once that lands.
  final ValueChanged<SportTeam> onChoose;

  /// True once a side has been tapped and its spin is running.
  final bool picking;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        color: c.bgCanvas,
        border: Border(top: BorderSide(color: c.hairlineLight)),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(ChummeRadius.lg)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          ChummeSpace.s4,
          ChummeSpace.s4,
          ChummeSpace.s4,
          ChummeSpace.s3 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: ChummeSpace.s3,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                Text(
                  'Who are you cheering for?',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700, color: c.textPrimary),
                ),
                Text(
                  'You’ll join their fans’ voice room',
                  style: TextStyle(fontSize: ChummeType.caption, color: c.textMuted),
                ),
              ],
            ),
            Row(
              spacing: ChummeSpace.s3,
              children: [
                for (final (:team, :accent) in teams)
                  Expanded(
                    child: _SideCard(team: team, accent: accent, onPressed: () => onChoose(team)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    // A second tap mid-spin would start a second celebration against the
    // first and land a side nobody chose.
    return IgnorePointer(
      ignoring: picking,
      child: AnimatedOpacity(opacity: picking ? 0 : 1, duration: dismiss, child: panel),
    );
  }
}

/// A club's card: its crest ringed in its colour, over its name, washed in the
/// colour from the top. The name stays white: a club colour behind or as text
/// can't be relied on to read.
class _SideCard extends StatelessWidget {
  const _SideCard({required this.team, required this.accent, required this.onPressed});

  final SportTeam team;
  final Color accent;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final shape = BorderRadius.circular(ChummeRadius.md);
    return Semantics(
      button: true,
      label: 'Support ${team.displayName}',
      excludeSemantics: true,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: shape,
          border: Border.all(color: accent.withValues(alpha: 0.7), width: 1.5),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [accent.withValues(alpha: 0.3), accent.withValues(alpha: 0.06)],
          ),
        ),
        // Its own Material, so the ripple draws over the wash.
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: ChummeSpace.s2,
                vertical: ChummeSpace.s3,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: ChummeSpace.s2,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.bgCanvas.withValues(alpha: 0.6),
                      border: Border.all(color: accent, width: 2),
                    ),
                    child: TeamCrest(team: team, size: 34),
                  ),
                  Text(
                    team.displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: ChummeType.bodySm,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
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
