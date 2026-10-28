import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/fixture_format.dart';
import '../data/sport_models.dart';
import 'team_crest.dart';

/// One fixture as a scoreboard strip: home side, score, the middle (league,
/// clock or kickoff, fan room), score, away side, washed in both clubs'
/// colours. Tap a side to enter its match room on that side; tap the middle
/// to enter without picking one.
class FixtureCard extends StatefulWidget {
  const FixtureCard({
    super.key,
    required this.fixture,
    required this.onPressTeam,
    required this.onPressRoom,
  });

  final SportFixture fixture;
  final void Function(SportFixture fixture, SportTeam team) onPressTeam;
  final ValueChanged<SportFixture> onPressRoom;

  @override
  State<FixtureCard> createState() => _FixtureCardState();
}

class _FixtureCardState extends State<FixtureCard> {
  @override
  void didUpdateWidget(FixtureCard old) {
    super.didUpdateWidget(old);
    // A goal while the list refreshes is news a screen reader should hear.
    final f = widget.fixture;
    final homeDelta = f.homeScore - old.fixture.homeScore;
    final awayDelta = f.awayScore - old.fixture.awayScore;
    if (homeDelta == 0 && awayDelta == 0) return;
    final scorer = homeDelta > 0
        ? f.homeTeam.displayName
        : (awayDelta > 0 ? f.awayTeam.displayName : null);
    SemanticsService.sendAnnouncement(
      View.of(context),
      '${scorer != null ? 'Goal, $scorer. ' : 'Score updated. '}'
      '${f.homeTeam.displayName} ${f.homeScore}, ${f.awayTeam.displayName} ${f.awayScore}.',
      Directionality.of(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final f = widget.fixture;
    final sides = resolveSideColors(
      f.homeTeam,
      f.awayTeam,
      fallback: (home: c.brandPrimary, away: c.biasViolet),
    );
    final homeWon = f.isFinished && f.homeScore > f.awayScore;
    final awayWon = f.isFinished && f.awayScore > f.homeScore;
    // Once it's over the loser steps back; a draw keeps both.
    final homeDim = f.isFinished && awayWon;
    final awayDim = f.isFinished && homeWon;

    Widget side(SportTeam team, {required bool dim, bool won = false}) => _Side(
      team: team,
      dim: dim,
      won: won,
      onPressed: team.id == null ? null : () => widget.onPressTeam(f, team),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ChummeRadius.md),
        border: Border.all(
          color: f.isLive ? ChummeColors.liveBorder : c.textPrimary.withValues(alpha: 0.06),
        ),
        // A live strip glows faintly so it stands out while scrolling.
        boxShadow: f.isLive
            ? [
                BoxShadow(
                  color: ChummeColors.live.withValues(alpha: 0.16),
                  blurRadius: 16,
                  spreadRadius: -2,
                ),
              ]
            : null,
        gradient: LinearGradient(
          colors: [
            sides.home.withValues(alpha: 0.30),
            c.bgCanvas,
            c.bgCanvas,
            sides.away.withValues(alpha: 0.30),
          ],
          stops: const [0, 0.38, 0.62, 1],
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Row(
            children: [
              side(f.homeTeam, dim: homeDim, won: homeWon),
              _Score(score: f.hasScore ? f.homeScore : null, dim: homeDim),
              Expanded(
                child: _Middle(fixture: f, onPressed: () => widget.onPressRoom(f)),
              ),
              _Score(score: f.hasScore ? f.awayScore : null, dim: awayDim),
              side(f.awayTeam, dim: awayDim, won: awayWon),
            ],
          ),
        ),
      ),
    );
  }
}

/// Crest over the short team name. Tappable when the team has a match room.
/// The crest sits on a soft disc so a dark or transparent logo still reads
/// against the club-colour wash; a winner's name is set in full white.
class _Side extends StatelessWidget {
  const _Side({required this.team, required this.dim, required this.won, this.onPressed});

  final SportTeam team;
  final bool dim;
  final bool won;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final name = team.name.isNotEmpty ? team.name : team.displayName;
    final body = SizedBox(
      width: 74,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Opacity(
          opacity: dim ? 0.55 : 1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.bgCanvas.withValues(alpha: 0.5),
                  border: Border.all(color: c.textPrimary.withValues(alpha: 0.08)),
                ),
                child: TeamCrest(team: team, size: 32),
              ),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: ChummeType.bodySm,
                  fontWeight: won ? FontWeight.w700 : FontWeight.w600,
                  color: won ? c.textPrimary : c.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (onPressed == null) return Semantics(label: team.displayName, child: body);
    return Semantics(
      button: true,
      label: 'Support ${team.displayName}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(ChummeRadius.sm),
        child: body,
      ),
    );
  }
}

/// The big score. Flashes (with a haptic tick) when it changes, like RN
/// `useScoreFlash`. Empty before kickoff, when a 0 would mislead.
class _Score extends StatefulWidget {
  const _Score({required this.score, required this.dim});

  final int? score;
  final bool dim;

  @override
  State<_Score> createState() => _ScoreState();
}

class _ScoreState extends State<_Score> with SingleTickerProviderStateMixin {
  late final _flash = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didUpdateWidget(_Score old) {
    super.didUpdateWidget(old);
    if (old.score == null || widget.score == null || old.score == widget.score) return;
    HapticFeedback.mediumImpact();
    if (!MediaQuery.disableAnimationsOf(context)) _flash.forward(from: 0);
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final score = widget.score;
    return SizedBox(
      width: 46,
      child: score == null
          ? null
          : AnimatedBuilder(
              animation: _flash,
              builder: (context, child) => DecoratedBox(
                decoration: BoxDecoration(
                  // Up fast, then a slow fade (RN: 150ms in, 750ms out).
                  color: ChummeColors.live.withValues(
                    alpha:
                        0.28 *
                        (_flash.value < 0.17 ? _flash.value / 0.17 : (1 - _flash.value) / 0.83),
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: child,
              ),
              child: ExcludeSemantics(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$score',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: ChummeType.displayMd,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: widget.dim ? c.textMuted : c.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// League, then the clock (live), kickoff time or result, then the fan room:
/// how many are in it while live. Tapping it enters the room.
class _Middle extends StatelessWidget {
  const _Middle({required this.fixture, required this.onPressed});

  final SportFixture fixture;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final f = fixture;
    final live = f.isLive;
    final status = f.isFinished ? 'Final' : statusLabel(f);
    final count = live ? f.roomParticipantCount : null;
    final room = f.isFinished
        ? 'Recap'
        : count != null
        ? formatListenerCount(count)
        : (live ? 'Join' : 'Fan room');
    final roomColor = live ? ChummeColors.live : c.textMuted;

    return Semantics(
      button: true,
      label:
          '${f.league?.name ?? ''} ${f.homeTeam.displayName} ${f.hasScore ? f.homeScore : ''} '
          '${f.awayTeam.displayName} ${f.hasScore ? f.awayScore : ''}, $status. '
          '${live ? 'Join the fan room' : (f.isFinished ? 'Recap room' : 'Fan room')}'
          '${count != null ? ', $count listening' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(ChummeRadius.sm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: [
              if (f.league != null)
                Text(
                  f.league!.shortName.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: ChummeType.caption,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: c.textMuted,
                  ),
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 5,
                children: [
                  if (live) const _LiveDot(),
                  Flexible(
                    child: Text(
                      status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: ChummeType.body,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: live ? ChummeColors.live : c.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: roomColor.withValues(alpha: live ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(ChummeRadius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Icon(
                      live ? PhosphorIconsFill.microphone : PhosphorIconsRegular.chatCircle,
                      size: 11,
                      color: roomColor,
                    ),
                    Flexible(
                      child: Text(
                        room,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: ChummeType.caption,
                          fontWeight: FontWeight.w700,
                          color: roomColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveDot extends StatelessWidget {
  const _LiveDot();

  @override
  Widget build(BuildContext context) => Container(
    width: 6,
    height: 6,
    decoration: const BoxDecoration(color: ChummeColors.live, shape: BoxShape.circle),
  );
}
