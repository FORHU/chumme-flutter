import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/fixture_format.dart';
import '../data/sport_models.dart';
import 'team_crest.dart';

/// One fixture: status and league, both teams (tap one to enter its match
/// room on that side), venue and broadcast, and the fan-room pill (enter
/// without picking a side). Port of RN `modules/sports/components/FixtureCard.tsx`.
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
    final t = Theme.of(context).textTheme;
    final f = widget.fixture;
    final meta = [?f.venue, ?f.broadcast].join(' · ');
    final homeWon = f.isFinished && f.homeScore > f.awayScore;
    final awayWon = f.isFinished && f.awayScore > f.homeScore;

    TeamScoreRow row(SportTeam team, int score, {required bool won}) => TeamScoreRow(
      team: team,
      score: f.hasScore ? score : null,
      winning: won,
      finished: f.isFinished,
      onPressed: team.id == null ? null : () => widget.onPressTeam(f, team),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: f.isLive ? c.surfaceCard : c.bgCanvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: f.isLive ? ChummeColors.liveBorder : c.textPrimary.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: ChummeSpace.s2),
            child: Row(
              children: [
                _StatusChip(fixture: f),
                const Spacer(),
                Flexible(
                  child: Text(
                    f.league?.shortName ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelSmall?.copyWith(color: c.textMuted, fontWeight: FontWeight.w400),
                  ),
                ),
              ],
            ),
          ),
          row(f.homeTeam, f.homeScore, won: homeWon),
          row(f.awayTeam, f.awayScore, won: awayWon),
          if (meta.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: ChummeSpace.s1),
              child: Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.labelSmall?.copyWith(color: c.textMuted, fontWeight: FontWeight.w400),
              ),
            ),
          _RoomPill(fixture: f, onPressed: () => widget.onPressRoom(f)),
        ],
      ),
    );
  }
}

/// Clock while live (on the DS live badge), FT on a chip, else kickoff time
/// or ESPN's wording.
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.fixture});

  final SportFixture fixture;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final label = statusLabel(fixture);
    if (fixture.isLive) return ChummeBadge(label: label, tone: ChummeBadgeTone.live);
    final text = Text(
      label,
      style: TextStyle(
        fontSize: fixture.isFinished ? ChummeType.caption : ChummeType.bodySm,
        fontWeight: fixture.isFinished ? FontWeight.w700 : FontWeight.w600,
        letterSpacing: fixture.isFinished ? 0.4 : 0,
        color: c.textMuted,
      ),
    );
    if (!fixture.isFinished) return text;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.surfaceCard, borderRadius: BorderRadius.circular(7)),
      child: text,
    );
  }
}

/// A side of a fixture: club colour bar, crest, name, score. Tappable when the
/// team has a match room. The score flashes (with a haptic tick) when it
/// changes, like RN `useScoreFlash`.
class TeamScoreRow extends StatefulWidget {
  const TeamScoreRow({
    super.key,
    required this.team,
    required this.score,
    required this.winning,
    required this.finished,
    this.onPressed,
  });

  final SportTeam team;

  /// Null before kickoff, when a 0 would mislead.
  final int? score;
  final bool winning;
  final bool finished;
  final VoidCallback? onPressed;

  @override
  State<TeamScoreRow> createState() => _TeamScoreRowState();
}

class _TeamScoreRowState extends State<TeamScoreRow> with SingleTickerProviderStateMixin {
  late final _flash = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didUpdateWidget(TeamScoreRow old) {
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
    final team = widget.team;
    final score = widget.score;
    // Winners stand out; once it's over, everyone steps back a shade.
    final emphasis = widget.winning;
    final nameColor = widget.finished
        ? (emphasis ? c.textSecondary : c.textMuted)
        : (emphasis ? c.textPrimary : c.textSecondary);

    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        spacing: 11,
        children: [
          Container(
            width: 3,
            height: 26,
            decoration: BoxDecoration(
              color: teamColor(team, c.brandPrimaryPressed),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          TeamCrest(team: team),
          Expanded(
            child: Text(
              team.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: ChummeType.body,
                color: nameColor,
                fontWeight: emphasis ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          if (score != null)
            AnimatedBuilder(
              animation: _flash,
              builder: (context, child) => DecoratedBox(
                decoration: BoxDecoration(
                  // Up fast, then a slow fade (RN: 150ms in, 750ms out).
                  color: ChummeColors.live.withValues(
                    alpha:
                        0.28 *
                        (_flash.value < 0.17 ? _flash.value / 0.17 : (1 - _flash.value) / 0.83),
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: child,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 16),
                  child: Text(
                    '$score',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: ChummeType.subtitle,
                      color: nameColor,
                      fontWeight: emphasis && !widget.finished ? FontWeight.w800 : FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (widget.onPressed == null) return Semantics(label: team.displayName, child: row);
    return Semantics(
      button: true,
      label:
          'Support ${team.displayName}${widget.winning ? ', winning' : ''}${score != null ? ', $score' : ''}',
      excludeSemantics: true,
      child: InkWell(onTap: widget.onPressed, borderRadius: BorderRadius.circular(8), child: row),
    );
  }
}

/// Enter the match room without picking a side: filled while live (with how
/// many are listening, when the API tracks it), muted once it's over.
class _RoomPill extends StatelessWidget {
  const _RoomPill({required this.fixture, required this.onPressed});

  final SportFixture fixture;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final live = fixture.isLive;
    final finished = fixture.isFinished;
    final label = finished ? 'Recap room' : (live ? 'Join the fan room' : 'Fan room open');
    final count = live ? fixture.roomParticipantCount : null;
    final fg = live ? c.textOnBrand : (finished ? c.textMuted : c.textSecondary);

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Semantics(
        button: true,
        label:
            '$label${count != null ? ', $count listening' : ''}: '
            '${fixture.homeTeam.displayName} vs ${fixture.awayTeam.displayName}',
        excludeSemantics: true,
        child: Material(
          color: live ? ChummeColors.live : (finished ? c.surfaceCard : ChummePalette.transparent),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
            side: BorderSide(
              color: live
                  ? ChummeColors.live
                  : (finished ? ChummePalette.transparent : c.borderStrong),
            ),
          ),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(11),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                child: Row(
                  spacing: 8,
                  children: [
                    Icon(
                      live ? PhosphorIconsFill.microphone : PhosphorIconsRegular.chatCircle,
                      size: 15,
                      color: fg,
                    ),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: ChummeType.bodySm,
                          fontWeight: finished ? FontWeight.w600 : FontWeight.w700,
                          color: fg,
                        ),
                      ),
                    ),
                    if (count != null)
                      Text(
                        formatListenerCount(count),
                        style: TextStyle(
                          fontSize: ChummeType.bodySm,
                          fontWeight: FontWeight.w700,
                          color: fg.withValues(alpha: 0.85),
                        ),
                      ),
                    Icon(PhosphorIconsBold.caretRight, size: 14, color: fg),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
