import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/fixture_format.dart';
import '../data/sport_models.dart';
import 'team_crest.dart';

/// The board's ground: lifted off the near-black page (RN
/// `backgrounds.secondary`). The VS badge cuts through the rail in it.
const _boardColor = ChummePalette.grey920;

/// Chrome keeps its shape: text still grows with the system setting, but past
/// about 1.4x a one-line board pushes the messages off the screen (RN
/// `MAX_FONT_SCALE`).
const _maxTextScale = 1.4;

/// One side of the board, already placed left or right.
class _BoardSide {
  const _BoardSide({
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

/// The broadcast strip at the top of a match room: names either side of the
/// goals, the clock on the right, and the crowd noise along the bottom edge.
/// Port of RN `modules/sports/components/MatchScoreboard.tsx`, without its
/// spark burst.
class MatchScoreboard extends StatefulWidget {
  const MatchScoreboard({
    super.key,
    required this.fixture,
    required this.homeColor,
    required this.awayColor,
    required this.homeMessages,
    required this.awayMessages,
    this.mirrored = false,
  });

  final SportFixture fixture;

  /// The resolved pair the message columns use, so the rail reads as a key.
  final Color homeColor;
  final Color awayColor;

  /// Messages loaded per side: the input to the noise bar.
  final int homeMessages;
  final int awayMessages;

  /// Away on the left: set when you support the home team. Your column is
  /// always the right one, and the rail's two colours have to sit over the
  /// columns they stand for, so the board turns round with them. Each number
  /// stays against its own club's name, so the score still reads right.
  final bool mirrored;

  @override
  State<MatchScoreboard> createState() => _MatchScoreboardState();
}

class _MatchScoreboardState extends State<MatchScoreboard> with SingleTickerProviderStateMixin {
  /// Gold wash over the board when the score changes (RN `useScoreFlash`).
  /// At rest at 1, which is fully faded out.
  late final _flash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    value: 1,
  );

  String? get _scoreKey =>
      widget.fixture.hasScore ? '${widget.fixture.homeScore}-${widget.fixture.awayScore}' : null;

  @override
  void didUpdateWidget(MatchScoreboard old) {
    super.didUpdateWidget(old);
    // Home-first whichever way round it's drawn: a mirror is not a goal.
    final before = old.fixture.hasScore
        ? '${old.fixture.homeScore}-${old.fixture.awayScore}'
        : null;
    if (before != null &&
        _scoreKey != null &&
        before != _scoreKey &&
        !MediaQuery.disableAnimationsOf(context)) {
      _flash.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.fixture;
    final home = _BoardSide(
      team: f.homeTeam,
      color: widget.homeColor,
      goals: f.hasScore ? f.homeScore : null,
      messages: widget.homeMessages,
    );
    final away = _BoardSide(
      team: f.awayTeam,
      color: widget.awayColor,
      goals: f.hasScore ? f.awayScore : null,
      messages: widget.awayMessages,
    );
    final (left, right) = widget.mirrored ? (away, home) : (home, away);

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _maxTextScale,
      child: ColoredBox(
        color: _boardColor,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: FadeTransition(
                  opacity: Tween(
                    begin: 0.28,
                    end: 0.0,
                  ).animate(CurvedAnimation(parent: _flash, curve: Curves.easeOutQuad)),
                  child: const ColoredBox(color: ChummePalette.gold400),
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Strip(left: left, right: right, fixture: f),
                _ActivityBar(left: left, right: right),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Names, goals and clock. The goals sit on the true centre line: the two
/// names share the width equally, and the padding either side leaves room
/// for the clock on the right and mirrors it on the left.
class _Strip extends StatelessWidget {
  const _Strip({required this.left, required this.right, required this.fixture});

  final _BoardSide left;
  final _BoardSide right;
  final SportFixture fixture;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final live = fixture.isLive;
    final status = statusLabel(fixture);
    final name = t.labelLarge?.copyWith(
      fontSize: ChummeType.bodySm,
      fontWeight: FontWeight.w700,
      letterSpacing: 0,
      color: c.textPrimary,
    );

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
                    text: '–',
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
                fontSize: ChummeType.title,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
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
                fontSize: ChummeType.subtitle,
                fontWeight: FontWeight.w700,
                color: c.textMuted,
              ),
            ),
          );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s2),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 60),
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    spacing: 7,
                    children: [
                      TeamCrest(team: left.team, size: 18),
                      Flexible(
                        child: Text(
                          left.team.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: name,
                        ),
                      ),
                    ],
                  ),
                ),
                score,
                Expanded(
                  child: Row(
                    spacing: 7,
                    children: [
                      Flexible(
                        child: Text(
                          right.team.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: name,
                        ),
                      ),
                      TeamCrest(team: right.team, size: 18),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (status.isNotEmpty)
            Positioned(
              right: 12,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 56),
                child: Semantics(
                  label: live ? 'Live, $status' : status,
                  excludeSemantics: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      if (live)
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            color: ChummeColors.live,
                            shape: BoxShape.circle,
                          ),
                          child: SizedBox.square(dimension: 6),
                        ),
                      Flexible(
                        child: Text(
                          status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: ChummeType.caption,
                            fontWeight: FontWeight.w700,
                            color: live ? ChummeColors.live : c.textMuted,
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
    );
  }
}

/// The VS badge riding the seam, and the rail it fits inside. The rail is
/// sized from the badge, which is what people actually watch move.
const double _vsWidth = 38;
const double _railHeight = 18;

/// A silent room is a dead heat: both sides hold half the rope.
const double _even = 0.5;

/// RN's spring for the seam: a little overshoot, so it reads as a rope being
/// hauled taut rather than a value being written.
const _seamSpring = SpringDescription(mass: 0.55, stiffness: 150, damping: 13);

/// How bright the leader's half flashes when it gains (RN `BEAT_STRENGTH`).
const double _beatStrength = 0.55;

/// How far the badge is knocked, and how much it swells (RN `SHAKE_PX`,
/// `POP_SCALE`).
const double _shakePx = 5;
const double _popScale = 0.22;

/// The tug of war along the bottom of the board. The rail is always full, both
/// clubs' colours meeting at a seam that sits where the balance of messages
/// sits; the louder side shoves it away from itself.
///
/// When the side in front gains, its half flashes and the badge is knocked
/// away from it. A side that's behind gains ground silently: a pulse on every
/// message would strobe in a busy room and say nothing.
class _ActivityBar extends StatefulWidget {
  const _ActivityBar({required this.left, required this.right});

  final _BoardSide left;
  final _BoardSide right;

  @override
  State<_ActivityBar> createState() => _ActivityBarState();
}

class _ActivityBarState extends State<_ActivityBar> with TickerProviderStateMixin {
  late final _seam = AnimationController.unbounded(vsync: this, value: _target);

  /// One hit: the beat on the leader's half, the shake and pop on the badge.
  late final _hit = AnimationController(vsync: this, duration: const Duration(milliseconds: 440));

  /// Which half the last hit lit, and which way it knocked the badge (+1 is
  /// rightwards: the left side gained).
  bool _hitLeft = true;

  /// Counts by club, not by side of the screen: changing sides mirrors the
  /// board, and that isn't anybody gaining a message.
  late Map<String, int> _seen = _counts;

  static final _beat = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 80),
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: Curves.easeOutQuad)),
      weight: 360,
    ),
  ]);
  static final _shake = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 55),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: -0.62), weight: 50),
    TweenSequenceItem(tween: Tween(begin: -0.62, end: 0.3), weight: 45),
    TweenSequenceItem(tween: Tween(begin: 0.3, end: 0.0), weight: 75),
    TweenSequenceItem(tween: ConstantTween(0.0), weight: 215),
  ]);
  static final _pop = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 85),
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: Curves.easeOutQuad)),
      weight: 290,
    ),
    TweenSequenceItem(tween: ConstantTween(0.0), weight: 65),
  ]);

  Map<String, int> get _counts => {
    widget.left.id: widget.left.messages,
    widget.right.id: widget.right.messages,
  };

  double get _target {
    final l = widget.left.messages;
    final total = l + widget.right.messages;
    return total == 0 ? _even : l / total;
  }

  @override
  void didUpdateWidget(_ActivityBar old) {
    super.didUpdateWidget(old);
    final previous = _seen;
    _seen = _counts;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    if (reduceMotion) {
      _seam.value = _target;
      return;
    }
    if (_seam.value != _target) {
      _seam.animateWith(SpringSimulation(_seamSpring, _seam.value, _target, _seam.velocity));
    }

    // A club with no previous count hasn't gained anything: that's the first
    // build after the teams changed, and nobody has said a word yet.
    bool gained(_BoardSide s) => s.messages > (previous[s.id] ?? s.messages);
    final l = widget.left;
    final r = widget.right;
    // Judged after the message lands, so the one that takes the lead beats.
    if (gained(l) && l.messages > r.messages) {
      _hitLeft = true;
      _hit.forward(from: 0);
    } else if (gained(r) && r.messages > l.messages) {
      _hitLeft = false;
      _hit.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _seam.dispose();
    _hit.dispose();
    super.dispose();
  }

  String _said(int n) => '$n ${n == 1 ? 'message' : 'messages'}';

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final l = widget.left;
    final r = widget.right;
    // The badge takes the leader's colour; a dead heat stays neutral.
    final lead = l.messages == r.messages
        ? c.hairlineLight
        : l.messages > r.messages
        ? l.color
        : r.color;

    // A sentence, not a progress bar: two sides share one rail, and not a
    // live region, which would talk over the voice notes it describes.
    return Semantics(
      label: l.messages + r.messages == 0
          ? 'Room noise: even, nobody has spoken yet'
          : 'Room noise. ${l.team.displayName} ${_said(l.messages)}, '
                '${r.team.displayName} ${_said(r.messages)}',
      excludeSemantics: true,
      child: SizedBox(
        height: _railHeight,
        child: LayoutBuilder(
          builder: (context, box) => AnimatedBuilder(
            animation: Listenable.merge([_seam, _hit]),
            builder: (context, _) {
              final width = box.maxWidth;
              // Clamped: the spring overshoots past either end.
              final seam = _seam.value.clamp(0.0, 1.0);
              final beat = _beat.transform(_hit.value) * _beatStrength;
              final direction = _hitLeft ? 1.0 : -1.0;
              final badgeX = (seam * width - _vsWidth / 2).clamp(1.0, width - _vsWidth - 1);
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  _Fill(left: 0, width: seam * width, color: l.color, beat: _hitLeft ? beat : 0),
                  _Fill(
                    left: seam * width,
                    width: (1 - seam) * width,
                    color: r.color,
                    beat: _hitLeft ? 0 : beat,
                  ),
                  Positioned(
                    left: badgeX + _shake.transform(_hit.value) * direction * _shakePx,
                    top: 0,
                    bottom: 0,
                    child: Transform.scale(
                      scale: 1 + _pop.transform(_hit.value) * _popScale,
                      child: Container(
                        width: _vsWidth,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _boardColor,
                          borderRadius: BorderRadius.circular(_railHeight / 2),
                          border: Border.all(color: lead, width: 1.5),
                        ),
                        child: Text(
                          'VS',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            fontSize: ChummeType.caption,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: c.textPrimary,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// One side's half of the rail, with its beat (a white wash) inside it, so the
/// flash stops dead at the seam.
class _Fill extends StatelessWidget {
  const _Fill({required this.left, required this.width, required this.color, required this.beat});

  final double left;
  final double width;
  final Color color;
  final double beat;

  @override
  Widget build(BuildContext context) => Positioned(
    left: left,
    top: 0,
    bottom: 0,
    width: width,
    child: ColoredBox(color: Color.alphaBlend(ChummePalette.white.withValues(alpha: beat), color)),
  );
}
