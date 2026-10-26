import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/network/connectivity.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../community/widgets/chat_message_list_skeleton.dart';
import '../data/fixture_format.dart';
import '../data/match_rows.dart';
import '../data/sport_models.dart';
import '../providers/match_room_providers.dart';
import '../widgets/match_composer.dart';
import '../widgets/match_message_row.dart';
import '../widgets/match_scoreboard.dart';
import '../widgets/side_picker.dart';

/// A fixture's match room: the scoreboard, the two sides' voice notes in two
/// columns (yours on the right), and the sports bot's commentary between
/// them. Port of RN `app/(tabs)/sports/match.tsx`.
///
/// Not ported yet: stadium ambience, the first-visit tutorial, the crest spin
/// when picking a side, the club-crest backdrop, auto-playing a column of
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

class _Room extends ConsumerWidget {
  const _Room({required this.fixture, required this.preferredTeamId});

  final SportFixture fixture;
  final String? preferredTeamId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          count != null ? '${formatListenerCount(count)} here' : 'Match room',
          style: TextStyle(
            fontSize: ChummeType.bodySm,
            fontWeight: FontWeight.w600,
            color: c.textMuted,
          ),
        ),
        actions: [
          if (mine != null)
            Padding(
              padding: const EdgeInsets.only(right: ChummeSpace.s3),
              child: _SideChip(
                name: mine.displayName,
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
                    isLoadingMore: room.isLoadingMore,
                    emptyText: room.error ?? 'No messages yet — say something.',
                    onNearOldest: room.hasMore ? controller.loadMore : null,
                  ),
          ),
          SafeArea(
            top: false,
            child: !sideLoaded
                ? const SizedBox(height: 56)
                : mine == null
                ? SidePicker(
                    teams: [(team: home, accent: colors.home), (team: away, accent: colors.away)],
                    onChoose: (team) {
                      final id = team.id;
                      if (id != null) ref.read(matchSideProvider(sideArgs).notifier).choose(id);
                    },
                  )
                : MatchComposer(
                    accent: sideColors[mine.id] ?? c.brandPrimary,
                    offlineNotice: offlineNotice,
                    onSendVoice: (take) => controller.sendVoice(take, sportTeamId: mine.id!),
                  ),
          ),
        ],
      ),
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
    required this.isLoadingMore,
    required this.emptyText,
    required this.onNearOldest,
  });

  final List<MatchRow> rows;
  final String? mySideId;
  final Map<String, Color> sideColors;
  final bool isLoadingMore;
  final String emptyText;
  final VoidCallback? onNearOldest;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(ChummeSpace.s6),
          child: Text(
            emptyText,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: ChummeType.bodySm, color: context.chumme.colors.textMuted),
          ),
        ),
      );
    }
    return NotificationListener<ScrollNotification>(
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
  }
}

/// Your side, in its colour. Tapping it brings the picker back.
class _SideChip extends StatelessWidget {
  const _SideChip({required this.name, required this.color, required this.onPressed});

  final String name;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'You are supporting $name. Change side.',
    excludeSemantics: true,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 120),
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color),
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s2),
          minimumSize: const Size(0, 28),
          tapTargetSize: MaterialTapTargetSize.padded,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: ChummeType.caption, fontWeight: FontWeight.w700, color: color),
        ),
      ),
    ),
  );
}
