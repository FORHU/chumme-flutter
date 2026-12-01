import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
import '../../../core/files/file_upload_repository.dart';
import '../../../core/logging/logger.dart';
import '../../../core/storage/storage_keys.dart';
import '../../community/data/community_socket.dart' show ensureRoomSocketProvider;
import '../../community/providers/voice_recording.dart' show VoiceTake;
import '../data/match_socket.dart';
import '../data/sport_message.dart';
import '../data/sport_models.dart';
import '../data/sports_repository.dart';
import 'sports_providers.dart';

/// How often an open room re-reads its fixture (RN `PARTICIPANT_POLL_MS`):
/// tighter than the list's 60s, since you're watching this one match.
const matchBoardPollInterval = Duration(seconds: 30);

/// History pages, as RN.
const matchMessagePageSize = 50;

/// The fixture behind a match room, re-read every [matchBoardPollInterval]:
/// the score, the clock and the head count all come from that one row. There
/// is no single-fixture endpoint, so like RN it re-reads the Sports tab's
/// window and picks this fixture out. Null once it has aged out of the window.
///
/// A failed or empty re-read keeps the last fixture on screen; a board that
/// blanks out mid-match is worse than one a poll behind.
final matchFixtureProvider = AsyncNotifierProvider.autoDispose
    .family<MatchFixture, SportFixture?, String>(MatchFixture.new);

class MatchFixture extends AsyncNotifier<SportFixture?> {
  MatchFixture(this.eventId);

  final String eventId;

  @override
  Future<SportFixture?> build() async {
    final timer = Timer.periodic(matchBoardPollInterval, (_) => _poll());
    ref.onDispose(timer.cancel);
    return _fetch();
  }

  Future<SportFixture?> _fetch() async {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day);
    final fixtures = await ref
        .read(sportsRepositoryProvider)
        .fixtures(
          from: from,
          to: from.add(const Duration(days: fixtureWindowDays)),
        );
    return fixtures.where((f) => f.id == eventId).firstOrNull;
  }

  Future<void> _poll() async {
    try {
      final fixture = await _fetch();
      if (ref.mounted && fixture != null) state = AsyncData(fixture);
    } catch (_) {
      // Keep the last known board.
    }
  }
}

/// The side you support in a match room, remembered per fixture. RN
/// `useMatchSide`. [preferredTeamId] is the crest that was tapped to get here:
/// an explicit choice, so it wins over (and replaces) a stored side. The
/// caller passes it only if it's one of the two teams.
typedef MatchSideArgs = ({String eventId, String? preferredTeamId});

final matchSideProvider = AsyncNotifierProvider.autoDispose
    .family<MatchSide, String?, MatchSideArgs>(MatchSide.new);

class MatchSide extends AsyncNotifier<String?> {
  MatchSide(this.args);

  final MatchSideArgs args;

  String get _key => StorageKeys.sportsSide(args.eventId);

  @override
  Future<String?> build() async {
    final preferred = args.preferredTeamId;
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_key);
      if (preferred != null && preferred != stored) await prefs.setString(_key, preferred);
      return preferred ?? stored;
    } catch (_) {
      return preferred; // unreadable storage: ask again
    }
  }

  Future<void> choose(String teamId) async {
    state = AsyncData(teamId);
    try {
      await (await SharedPreferences.getInstance()).setString(_key, teamId);
    } catch (_) {
      // Not remembered next time; the side still applies now.
    }
  }

  /// Brings the picker back. The stored side stays until a new one is picked,
  /// as in RN.
  void clear() => state = const AsyncData(null);
}

class MatchRoomState {
  const MatchRoomState({
    this.messages = const [],
    this.isLoading = true,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.nextCursor,
    this.error,
    this.isConnected = true,
    this.sendError,
  });

  /// Newest first, as the server pages them and the inverted list draws them.
  final List<SportMessage> messages;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final String? nextCursor;

  /// Why the history didn't load. Live messages still arrive.
  final String? error;

  /// Starts true so the room doesn't flash an offline notice before the
  /// socket has been read, as RN.
  final bool isConnected;

  /// The server refused a message (`sport_message_failed`). Shown once, then
  /// cleared with [MatchRoomController.clearSendError].
  final String? sendError;

  static const _keep = Object();

  MatchRoomState copyWith({
    List<SportMessage>? messages,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    Object? nextCursor = _keep,
    Object? error = _keep,
    bool? isConnected,
    Object? sendError = _keep,
  }) => MatchRoomState(
    messages: messages ?? this.messages,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    hasMore: hasMore ?? this.hasMore,
    nextCursor: identical(nextCursor, _keep) ? this.nextCursor : nextCursor as String?,
    error: identical(error, _keep) ? this.error : error as String?,
    isConnected: isConnected ?? this.isConnected,
    sendError: identical(sendError, _keep) ? this.sendError : sendError as String?,
  );
}

final matchRoomControllerProvider = NotifierProvider.autoDispose
    .family<MatchRoomController, MatchRoomState, String>(MatchRoomController.new);

/// One open match room: history over REST, live messages over the socket.
/// Port of RN `useMatchRoom`, keyed by the fixture id.
///
/// The sports bot's posts ("Kick off — …", "GOAL — 1-0 34'") are written by
/// the API's poller, a process with no socket server, and chumme-api never
/// calls its `broadcastMatchSystemMessage`. So they don't arrive live: RN only
/// shows them after reopening the room. Here the room re-reads its newest
/// page whenever the board poll sees the match live or its score or status
/// change, which brings each bot post in within a poll of being written.
class MatchRoomController extends Notifier<MatchRoomState> {
  MatchRoomController(this.eventId);

  final String eventId;
  late MatchRoomSocket _socket;

  @override
  MatchRoomState build() {
    final socket = MatchRoomSocket(
      eventId: eventId,
      onMessage: _upsert,
      onSendFailed: (reason) => state = state.copyWith(sendError: reason),
      onStatusChanged: () => state = state.copyWith(isConnected: _socket.connected),
    );
    _socket = socket;
    ref.onDispose(socket.detach);

    ref.listen(matchFixtureProvider(eventId), (previous, next) {
      final before = previous?.value;
      final after = next.value;
      if (after == null || identical(before, after)) return;
      final moved =
          before != null &&
          (before.status != after.status ||
              before.homeScore != after.homeScore ||
              before.awayScore != after.awayScore);
      if (after.isLive || moved) refreshLatest();
    });

    Future.microtask(() async {
      await _loadHistory();
      if (!ref.mounted) return;
      await socket.attach(ref.read(ensureRoomSocketProvider));
    });
    return const MatchRoomState();
  }

  Future<void> retry() => _loadHistory();

  /// The next page back, when the list nears its oldest message. A failure
  /// isn't worth a banner: what's on screen is still right.
  Future<void> loadMore() async {
    final cursor = state.nextCursor;
    if (!state.hasMore || state.isLoadingMore || cursor == null) return;
    state = state.copyWith(isLoadingMore: true);
    try {
      final page = await ref
          .read(sportsRepositoryProvider)
          .matchMessages(eventId, limit: matchMessagePageSize, before: cursor);
      if (!ref.mounted) return;
      state = state.copyWith(
        messages: _merge(state.messages, page.items),
        hasMore: page.hasMore,
        nextCursor: page.nextCursor,
        isLoadingMore: false,
      );
    } catch (_) {
      if (ref.mounted) state = state.copyWith(isLoadingMore: false);
    }
  }

  /// Folds in the newest page: whatever the socket didn't deliver, which in
  /// practice is the sports bot's posts.
  Future<void> refreshLatest() async {
    if (state.isLoading) return;
    try {
      final page = await ref
          .read(sportsRepositoryProvider)
          .matchMessages(eventId, limit: matchMessagePageSize);
      if (ref.mounted) state = state.copyWith(messages: _merge(state.messages, page.items));
    } catch (_) {
      // The next poll tries again.
    }
  }

  void clearSendError() => state = state.copyWith(sendError: null);

  /// Uploads a recorded [take] and sends it for [sportTeamId]. Returns null
  /// once it's sent, or why it wasn't. Nothing is shown until the server's
  /// broadcast comes back, as RN: the room renders the server's row.
  Future<String?> sendVoice(VoiceTake take, {required String sportTeamId}) async {
    final String fileId;
    try {
      final uploaded = await ref
          .read(fileUploadRepositoryProvider)
          .upload(
            File(take.path),
            category: 'recordings',
            contentType: 'audio/mp4',
            filename: take.path.split(RegExp(r'[/\\]')).last,
          );
      fileId = uploaded.id;
    } on ApiException catch (e) {
      Log.warn('[MatchRoom] Voice upload failed: ${e.message}');
      return 'Could not send voice message: ${errorMessage(e)}';
    } catch (e, st) {
      Log.error('[MatchRoom] Voice upload failed', e, st);
      return 'Could not send voice message.';
    } finally {
      take.discard();
    }

    if (!ref.mounted) return null;
    if (!state.isConnected) {
      return 'You went offline before the voice message could send. Please try again.';
    }
    _socket.sendVoice(
      sportTeamId: sportTeamId,
      voiceMessageId: fileId,
      duration: take.duration,
      waveform: take.waveform,
    );
    return null;
  }

  Future<String?> sendGeneratedVoice({
    required String fileId,
    required double duration,
    required List<double> waveform,
    required String sportTeamId,
  }) async {
    if (!state.isConnected) return 'Reconnect to the match room before posting.';
    _socket.sendVoice(
      sportTeamId: sportTeamId,
      voiceMessageId: fileId,
      duration: duration,
      waveform: waveform,
    );
    return null;
  }

  Future<void> _loadHistory() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final page = await ref
          .read(sportsRepositoryProvider)
          .matchMessages(eventId, limit: matchMessagePageSize);
      if (!ref.mounted) return;
      state = state.copyWith(
        // On a retry the socket is already live; keep what it delivered.
        messages: _merge(state.messages, page.items),
        hasMore: page.hasMore,
        nextCursor: page.nextCursor,
        isLoading: false,
      );
    } on ApiException catch (e) {
      Log.warn('[MatchRoom] Failed to load history: ${e.message}');
      if (ref.mounted) state = state.copyWith(isLoading: false, error: errorMessage(e));
    }
  }

  /// The server broadcasts to the sender too, so an id can arrive twice.
  void _upsert(SportMessage message) {
    if (state.messages.any((m) => m.id == message.id)) return;
    state = state.copyWith(messages: [message, ...state.messages]);
  }

  /// [current] plus whatever of [incoming] is new, newest first.
  static List<SportMessage> _merge(List<SportMessage> current, List<SportMessage> incoming) {
    final ids = {for (final m in current) m.id};
    final fresh = incoming.where((m) => !ids.contains(m.id)).toList();
    if (fresh.isEmpty) return current;
    return _newestFirst([...current, ...fresh]);
  }

  /// Stable, so messages with the same timestamp keep their order.
  static List<SportMessage> _newestFirst(List<SportMessage> messages) {
    final indexed = messages.indexed.toList()
      ..sort((a, b) {
        final byTime = b.$2.createdAt.compareTo(a.$2.createdAt);
        return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
      });
    return [for (final (_, m) in indexed) m];
  }
}
