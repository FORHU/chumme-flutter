import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/network/connectivity.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../community/widgets/synthetic_voice_sheet.dart';
import '../../../ds/widgets/widgets.dart';
import '../../community/widgets/chat_message_list_skeleton.dart';
import '../data/fixture_format.dart';
import '../data/match_rows.dart';
import '../data/sport_models.dart';
import '../providers/match_room_providers.dart';
import '../widgets/crest_spin_overlay.dart';
import '../widgets/match_composer.dart';
import '../widgets/match_message_row.dart';
import '../widgets/match_scoreboard.dart';
import '../widgets/side_picker.dart';
import '../widgets/team_crest.dart';
import '../widgets/match_tools_sheet.dart';
import '../data/sport_engagement.dart';

/// A fixture's match room: the scoreboard, the two sides' voice notes in two
/// columns (yours on the right), and the sports bot's commentary between
/// them. Port of RN `app/(tabs)/sports/match.tsx`.
///
/// Not ported yet: stadium ambience, the first-visit tutorial, the club-crest
/// backdrop, auto-playing a column of
/// rival clips, and translation (text messages only, which this room doesn't
/// send).
class MatchRoomScreen extends ConsumerWidget {
  const MatchRoomScreen({super.key, required this.eventId, this.preferredTeamId, this.seed});

  final String eventId;

  /// The crest tapped to get here: taken as your side, so entry is one tap.
  final String? preferredTeamId;

  /// The fixture as the list had it, so the board draws on the first frame
  /// instead of waiting for the room's own read.
  final SportFixture? seed;

  /// RN's pair fallback when two clubs' colours can't be told apart.
  static const _fallbackHome = ChummePalette.pink400;
  static const _fallbackAway = ChummePalette.blue500;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fixtureAsync = ref.watch(matchFixtureProvider(eventId));
    final fixture = fixtureAsync.value ?? seed;

    if (fixture == null) {
      final error = fixtureAsync.error;
      return Scaffold(
        appBar: AppBar(title: const Text('Match room')),
        body: error == null && fixtureAsync.isLoading
            ? const ChatMessageListSkeleton()
            : ChummeStateView(
                icon: PhosphorIconsRegular.soccerBall,
                title: error == null ? 'Match not found' : 'Couldn’t load this match',
                subtitle: error == null
                    ? 'It may have finished more than a few days ago.'
                    : 'Check your connection and try again.',
                onRetry: () => ref.invalidate(matchFixtureProvider(eventId)),
              ),
      );
    }
    return _Room(fixture: fixture, preferredTeamId: preferredTeamId);
  }
}

class _Room extends ConsumerStatefulWidget {
  const _Room({required this.fixture, required this.preferredTeamId});

  final SportFixture fixture;
  final String? preferredTeamId;

  @override
  ConsumerState<_Room> createState() => _RoomState();
}

class _RoomState extends ConsumerState<_Room> {
  /// The side that's been tapped but not yet written down: tapping a crest
  /// starts the spin, and the side is only chosen when that lands. Held here
  /// because committing replaces the picker, which would take the spin with it.
  SportTeam? _picking;

  @override
  void initState() {
    super.initState();
    // Entering by a crest is picking that side, so it gets the same spin. The
    // side itself is already taken by `matchSideProvider`; landing re-chooses
    // the same team, which is harmless.
    final preferred = widget.preferredTeamId;
    if (preferred == null) return;
    final fixture = widget.fixture;
    for (final team in [fixture.homeTeam, fixture.awayTeam]) {
      if (team.id == preferred) _picking = team;
    }
  }

  @override
  Widget build(BuildContext context) {
    final fixture = widget.fixture;
    final preferredTeamId = widget.preferredTeamId;
    final c = context.chumme.colors;
    final home = fixture.homeTeam;
    final away = fixture.awayTeam;
    String? valid(String? id) => id != null && (id == home.id || id == away.id) ? id : null;

    final sideArgs = (eventId: fixture.id, preferredTeamId: valid(preferredTeamId));
    final sideAsync = ref.watch(matchSideProvider(sideArgs));
    final sideLoaded = !sideAsync.isLoading;
    final mySideId = valid(sideAsync.value);

    final room = ref.watch(matchRoomControllerProvider(fixture.id));
    final controller = ref.read(matchRoomControllerProvider(fixture.id).notifier);
    ref.listen(matchRoomControllerProvider(fixture.id).select((s) => s.sendError), (_, error) {
      if (error == null) return;
      showChummeToast(context, error);
      controller.clearSendError();
    });

    final isOnline = ref.watch(isOnlineProvider).value ?? true;
    final offlineNotice = !isOnline
        ? 'No internet connection — voice notes can’t be sent'
        : !room.isConnected
        ? 'Reconnecting to the match room…'
        : null;

    final colors = resolveSideColors(
      home,
      away,
      fallback: (home: MatchRoomScreen._fallbackHome, away: MatchRoomScreen._fallbackAway),
    );
    final sideColors = {?home.id: colors.home, ?away.id: colors.away};
    final mine = mySideId == home.id ? home : (mySideId == away.id ? away : null);

    // Loaded messages per side: who's shouting now, not over the whole match.
    // The bot's messages belong to neither.
    var homeMessages = 0;
    var awayMessages = 0;
    for (final m in room.messages) {
      if (m.isSystem || m.sportTeamId == null) continue;
      if (m.sportTeamId == home.id) homeMessages++;
      if (m.sportTeamId == away.id) awayMessages++;
    }
    final rows = buildMatchRows(room.messages, mySideId);
    final count = fixture.roomParticipantCount;

    final picking = _picking;
    final scaffold = Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            if (count != null)
              Icon(PhosphorIconsFill.usersThree, size: 15, color: c.textMuted)
            else
              const SizedBox.shrink(),
            Text(
              count != null ? '${formatListenerCount(count)} here' : 'Match room',
              style: TextStyle(
                fontSize: ChummeType.bodySm,
                fontWeight: FontWeight.w600,
                color: c.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          if (mine?.id != null && ref.watch(currentUserProvider) != null)
            IconButton(
              tooltip: 'Create AI voice comment',
              onPressed: !isOnline || !room.isConnected
                  ? null
                  : () => showSyntheticVoiceSheet(
                      context,
                      maxSeconds: ref.read(currentUserProvider)?.syntheticVoiceMaxSeconds ?? 7,
                      onPost: (comment) => controller.sendGeneratedVoice(
                        fileId: comment.fileId,
                        duration: comment.duration,
                        waveform: comment.waveform,
                        sportTeamId: mine!.id!,
                      ),
                    ),
              icon: const Icon(Icons.record_voice_over_outlined),
            ),
          if (mine != null)
            Padding(
              padding: const EdgeInsets.only(right: ChummeSpace.s3),
              child: _SideChip(
                team: mine,
                color: sideColors[mine.id] ?? c.brandPrimary,
                onPressed: () => ref.read(matchSideProvider(sideArgs).notifier).clear(),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          MatchScoreboard(
            fixture: fixture,
            homeColor: colors.home,
            awayColor: colors.away,
            homeMessages: homeMessages,
            awayMessages: awayMessages,
            mirrored: mySideId != null && mySideId == home.id,
          ),
          Expanded(
            child: room.isLoading
                ? const ChatMessageListSkeleton()
                : _MessageList(
                    rows: rows,
                    mySideId: mySideId,
                    sideColors: sideColors,
                    // Your column is the right one; the rival's is the left.
                    rightColor: sideColors[mine?.id],
                    leftColor: mine == null
                        ? null
                        : sideColors[mine.id == home.id ? away.id : home.id],
                    isLoadingMore: room.isLoadingMore,
                    error: room.error,
                    onNearOldest: room.hasMore ? controller.loadMore : null,
                  ),
          ),
          TextButton.icon(
            onPressed: () => showMatchToolsSheet(context, fixture),
            icon: const Icon(Icons.sports_outlined, size: 18),
            label: const Text('Predictions, reminders & teams'),
          ),
          // The docks draw their own background down to the screen's edge, so
          // only the placeholder needs the safe area.
          if (!sideLoaded)
            const SafeArea(top: false, child: SizedBox(height: 56))
          else if (mine == null)
            SidePicker(
              teams: [(team: home, accent: colors.home), (team: away, accent: colors.away)],
              picking: picking != null,
              onChoose: (team) {
                if (team.id != null) setState(() => _picking = team);
              },
            )
          else
            MatchComposer(
              accent: sideColors[mine.id] ?? c.brandPrimary,
              sideName: mine.displayName,
              conversationPrompt: matchVoicePrompt(fixture),
              offlineNotice: offlineNotice,
              onSendVoice: (take) => controller.sendVoice(take, sportTeamId: mine.id!),
            ),
        ],
      ),
    );

    // Over the app bar too: this is the whole screen for the second it runs.
    return Stack(
      fit: StackFit.expand,
      children: [
        scaffold,
        if (picking != null)
          CrestSpinOverlay(
            team: picking,
            accent: sideColors[picking.id] ?? c.brandPrimary,
            onCommit: () => ref.read(matchSideProvider(sideArgs).notifier).choose(picking.id!),
            onDone: () => setState(() => _picking = null),
          ),
      ],
    );
  }
}

/// Newest at the bottom; new arrivals don't shove the view. Asks for the
/// next page back when you scroll near the oldest loaded message.
class _MessageList extends StatelessWidget {
  const _MessageList({
    required this.rows,
    required this.mySideId,
    required this.sideColors,
    required this.leftColor,
    required this.rightColor,
    required this.isLoadingMore,
    required this.error,
    required this.onNearOldest,
  });

  final List<MatchRow> rows;
  final String? mySideId;
  final Map<String, Color> sideColors;

  /// The two columns' colours, for the wash behind them. Null before you've
  /// picked a side, when there are no sides to tell apart.
  final Color? leftColor;
  final Color? rightColor;
  final bool isLoadingMore;
  final String? error;
  final VoidCallback? onNearOldest;

  @override
  Widget build(BuildContext context) {
    final Widget content = rows.isEmpty
        ? _EmptyRoom(error: error, accent: rightColor)
        : NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 400) onNearOldest?.call();
              return false;
            },
            child: ListView.builder(
              reverse: true,
              padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s2),
              itemCount: rows.length + (isLoadingMore ? 1 : 0),
              itemBuilder: (context, i) {
                if (i == rows.length) {
                  return const Padding(
                    padding: EdgeInsets.all(ChummeSpace.s3),
                    child: Center(
                      child: SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                final row = rows[i];
                return MatchMessageRow(
                  key: ValueKey(row.key),
                  row: row,
                  mySideId: mySideId,
                  sideColors: sideColors,
                );
              },
            ),
          );
    return Stack(
      children: [
        Positioned.fill(
          child: _ColumnWash(left: leftColor, right: rightColor),
        ),
        content,
      ],
    );
  }
}

/// A faint fade of each club's colour down its own column, with a hairline
/// where they meet: the two sides are told apart by more than the rail above.
class _ColumnWash extends StatelessWidget {
  const _ColumnWash({required this.left, required this.right});

  final Color? left;
  final Color? right;

  @override
  Widget build(BuildContext context) {
    if (left == null || right == null) return const SizedBox.shrink();
    Widget half(Color color) => Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.12), color.withValues(alpha: 0.02)],
          ),
        ),
      ),
    );
    return IgnorePointer(
      child: Row(
        children: [
          half(left!),
          ColoredBox(
            color: context.chumme.colors.hairlineFaint,
            child: const SizedBox(width: 1, height: double.infinity),
          ),
          half(right!),
        ],
      ),
    );
  }
}

/// A silent room: invites the first voice. [error] takes its place when the
/// history couldn't load.
class _EmptyRoom extends StatelessWidget {
  const _EmptyRoom({required this.error, required this.accent});

  final String? error;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final tone = accent ?? c.brandPrimary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(ChummeSpace.s6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: ChummeSpace.s3,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tone.withValues(alpha: 0.14),
                border: Border.all(color: tone.withValues(alpha: 0.4), width: 1.5),
              ),
              child: Icon(
                error == null ? PhosphorIconsFill.microphoneStage : PhosphorIconsRegular.cloudSlash,
                size: 32,
                color: Color.lerp(tone, c.textPrimary, 0.5),
              ),
            ),
            Text(
              error ?? 'No messages yet — say something.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: ChummeType.body,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            if (error == null)
              Text(
                'Tap the mic to send a quick voice note\nto the fans in this room.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: ChummeType.bodySm, height: 1.4, color: c.textMuted),
              ),
          ],
        ),
      ),
    );
  }
}

/// Your side: its crest and name, ringed in its colour, and a swap glyph that
/// says it can change. Tapping it brings the picker back.
class _SideChip extends StatelessWidget {
  const _SideChip({required this.team, required this.color, required this.onPressed});

  final SportTeam team;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Semantics(
      button: true,
      label: 'You are supporting ${team.displayName}. Change side.',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 160),
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: c.textPrimary,
            backgroundColor: color.withValues(alpha: 0.14),
            side: BorderSide(color: color, width: 1.5),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.padded,
            shape: const StadiumBorder(),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              TeamCrest(team: team, size: 18),
              Flexible(
                child: Text(
                  team.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: ChummeType.caption,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
              Icon(PhosphorIconsBold.arrowsLeftRight, size: 12, color: c.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
