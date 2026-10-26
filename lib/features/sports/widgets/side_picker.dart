import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/sport_models.dart';
import 'team_crest.dart';

/// "Who are you cheering for?" with a button per team. Port of RN
/// `SidePicker.tsx`, without the crest spin that confirms the choice.
///
/// It takes the composer's place rather than floating over it: there's
/// nothing to send until you've picked a side.
class SidePicker extends StatelessWidget {
  const SidePicker({super.key, required this.teams, required this.onChoose});

  final List<({SportTeam team, Color accent})> teams;
  final ValueChanged<SportTeam> onChoose;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ChummeSpace.s4,
        ChummeSpace.s3,
        ChummeSpace.s4,
        ChummeSpace.s3,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: ChummeSpace.s3,
        children: [
          Text(
            'Who are you cheering for?',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700, color: c.textPrimary),
          ),
          Row(
            spacing: ChummeSpace.s3,
            children: [
              for (final (:team, :accent) in teams)
                Expanded(
                  child: Semantics(
                    button: true,
                    label: 'Support ${team.displayName}',
                    excludeSemantics: true,
                    child: OutlinedButton(
                      onPressed: () => onChoose(team),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: accent,
                        side: BorderSide(color: accent, width: 1.5),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: ChummeSpace.s2,
                        children: [
                          TeamCrest(team: team, size: 22),
                          Flexible(
                            child: Text(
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
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
