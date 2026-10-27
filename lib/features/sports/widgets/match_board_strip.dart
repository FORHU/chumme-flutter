import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/fixture_format.dart';
import '../data/sport_models.dart';
import 'team_crest.dart';

/// One side of the board, already placed left or right.
class BoardSide {
  const BoardSide({
    required this.team,
    required this.color,
    required this.goals,
    required this.messages,
  });

  final SportTeam team;

  /// The colour this side's message column uses.
  final Color color;

  /// Null before there is a score worth showing.
  final int? goals;
  final int messages;

  String get id => team.id ?? team.espnId;
}

/// The top of the board: each club's crest and name either side of the score,
/// with the clock (or kickoff time) tucked under the score. The two halves
/// share the width equally, so the score sits on the true centre line.
class BoardStrip extends StatelessWidget {
  const BoardStrip({super.key, required this.left, required this.right, required this.fixture});

  final BoardSide left;
  final BoardSide right;
  final SportFixture fixture;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      ChummeSpace.s3,
      ChummeSpace.s3,
      ChummeSpace.s3,
      ChummeSpace.s2,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _TeamBlock(side: left)),
        _Centre(left: left, right: right, fixture: fixture),
        Expanded(child: _TeamBlock(side: right)),
      ],
    ),
  );
}

/// A crest ringed in its side's colour, over the club's name.
class _TeamBlock extends StatelessWidget {
  const _TeamBlock({required this.side});

  final BoardSide side;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.bgCanvas.withValues(alpha: 0.6),
            border: Border.all(color: side.color, width: 2),
          ),
          child: TeamCrest(team: side.team, size: 28),
        ),
        Text(
          side.team.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: ChummeType.bodySm,
            fontWeight: FontWeight.w700,
            color: c.textPrimary,
          ),
        ),
      ],
    );
  }
}

/// The goals, and the clock under them.
class _Centre extends StatelessWidget {
  const _Centre({required this.left, required this.right, required this.fixture});

  final BoardSide left;
  final BoardSide right;
  final SportFixture fixture;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final live = fixture.isLive;
    final status = statusLabel(fixture);

    final Widget score = left.goals != null && right.goals != null
        ? Semantics(
            label:
                '${left.team.displayName} ${left.goals}, ${right.team.displayName} ${right.goals}',
            excludeSemantics: true,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '${left.goals}'),
                  TextSpan(
                    text: ' – ',
                    style: TextStyle(
                      fontSize: ChummeType.subtitle,
                      fontWeight: FontWeight.w700,
                      color: c.textMuted,
                    ),
                  ),
                  TextSpan(text: '${right.goals}'),
                ],
              ),
              style: TextStyle(
                fontSize: ChummeType.displayMd,
                height: 1.15,
                fontWeight: FontWeight.w800,
                // Gold while it can still change; plain once it's history.
                color: live ? ChummePalette.gold400 : c.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          )
        // A dash, not "vs": the rail below already says that.
        : Semantics(
            label: 'No score yet',
            excludeSemantics: true,
            child: Text(
              '—',
              style: TextStyle(
                fontSize: ChummeType.displayMd,
                height: 1.15,
                fontWeight: FontWeight.w700,
                color: c.textMuted,
              ),
            ),
          );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          // The crests are 44 tall: centre the score on them.
          SizedBox(height: 44, child: Center(child: score)),
          if (status.isNotEmpty)
            Semantics(
              label: live ? 'Live, $status' : status,
              excludeSemantics: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: live ? ChummeColors.live.withValues(alpha: 0.16) : null,
                  borderRadius: BorderRadius.circular(ChummeRadius.pill),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 5,
                    children: [
                      if (live)
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            color: ChummeColors.live,
                            shape: BoxShape.circle,
                          ),
                          child: SizedBox.square(dimension: 6),
                        ),
                      Text(
                        status,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: ChummeType.caption,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: live ? ChummeColors.live : c.textMuted,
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
