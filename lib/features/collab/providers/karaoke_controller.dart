import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/files/file_upload_repository.dart';
import '../../../core/logging/logger.dart';
import '../../community/data/community_socket.dart';
import '../../community/providers/voice_recording.dart';
import '../data/lyrics_alignment.dart';
import '../data/lyrics_models.dart';
import '../data/music_repository.dart';
import '../data/studio_events.dart';
import '../data/studio_repository.dart';
import 'karaoke_state.dart';
import 'player_controller.dart';

/// The backing track the room sings to. Its own engine: the music player's
/// would be the app's, and a take must not pick up whatever it was playing.
final backingEngineProvider = Provider.autoDispose<AudioEngine>((ref) {
  final engine = JustAudioEngine();
  ref.onDispose(engine.dispose);
  return engine;
});

/// Plays a recorded take (or the merged preview) back.
final previewEngineProvider = Provider.autoDispose<AudioEngine>((ref) {
  final engine = JustAudioEngine();
  ref.onDispose(engine.dispose);
  return engine;
});

/// How many bytes a recorded take holds, 0 if the file is gone. A seam, so
/// tests needn't touch the disk.
final takeFileSizeProvider = Provider<Future<int> Function(String path)>(
  (ref) => (path) async {
    final file = File(path);
    return await file.exists() ? await file.length() : 0;
  },
);

final karaokeControllerProvider = NotifierProvider.autoDispose
    .family<KaraokeController, KaraokeState, KaraokeArgs>(KaraokeController.new);

/// RN `ACK_TIMEOUT_MS`: how long to wait for the server to confirm a take.
const audioChunkAckTimeout = Duration(seconds: 15);

/// RN `MIN_RECORDING_BYTES`. A file smaller than this is empty or just a
/// header: the microphone never captured anything.
const minRecordingBytes = 2048;

/// How long to wait for `recording_saved` after asking the server to merge.
const saveTimeout = Duration(seconds: 30);

/// Android's MediaRecorder throws if it is stopped before it has written a
/// frame, so a take is held open at least this long. RN
/// `MIN_RECORDING_DURATION_MS`.
const minTakeDuration = Duration(milliseconds: 700);

/// The karaoke screen's brain. A port of RN's `useLyricsRecordingCore`,
/// `useLyricsStudioEvents`, `useLyricsSessionEffects`, `useRecordingControls`,
/// `useTakeActions` and `useVoiceCollector`.
///
/// It owns the room's socket events, the backing track, the microphone and the
/// upload of each take, and keeps [KaraokeState] for the screen. Things the
/// screen has to show or ask arrive on [events].
///
/// How a take goes:
/// 1. The host presses record: a 3-2-1 countdown, sent to the room
///    (`recording_countdown`).
/// 2. At 0 the host starts the microphone, then the backing track, then tells
///    the server (`start-recording`), which tells everyone (`recording_started`).
/// 3. Singers start theirs on `recording_started`; listeners only play the
///    track.
/// 4. On stop each recording device uploads its take to S3 and confirms it to
///    the room with `audio_chunk`. The host's Save asks the server to merge
///    the takes it holds.
///
/// Not ported: RN's `join_lyrics_session` / `sync_playback_position` socket
/// events (the server has no handler for them), the word-level lyric
/// highlight (RN never supplies word timings), and its bundled sample songs
/// (the fallback for a song the API can't load).
class KaraokeController extends Notifier<KaraokeState> {
  KaraokeController(this.args);

  final KaraokeArgs args;

  /// The backing track's position. Read by the lyrics and the progress bar
  /// alone, so ~10 updates a second rebuild only them (RN
  /// `subscribeToPosition`).
  final positionMs = ValueNotifier<int>(0);

  /// The microphone level in dBFS while a take runs, for the visualizer.
  final metering = ValueNotifier<double>(-160);

  final _events = StreamController<KaraokeEvent>.broadcast();
  Stream<KaraokeEvent> get events => _events.stream;

  RoomSocket? _socket;
  Map<String, SocketHandler> _handlers = const {};
  VoiceRecorder? _recorder;
  StreamSubscription<double>? _levelSub;
  final List<StreamSubscription<Object?>> _subs = [];

  Timer? _recordTicker;
  Timer? _listenerCountdown;
  Timer? _saveTimer;

  /// From `clock`, not `Stopwatch()`, so tests can move time.
  final _takeClock = clock.stopwatch();

  String? _resolvedSongId;
  int _loadGeneration = 0;

  /// The id a take is filed under, and looked up by on Save: always the same
  /// value. `resolvedSongId` arrives asynchronously for a joiner, so a take
  /// recorded before it lands falls back to the loaded song's id, as RN does.
  String? get effectiveSongId => _resolvedSongId ?? state.song?.id;

  /// Set synchronously when the host starts locally, so the echoed
  /// `recording_started` doesn't start everything a second time.
  bool _producerStartedLocally = false;
  bool _stopping = false;
  bool _starting = false;
  bool _countdownInitiated = false;
  bool _initialQueueSent = false;
  bool _isClosingStudio = false;
  bool _left = false;

  /// A cancelled singer request the host may still approve: the server only
  /// learns of the cancel if it is quick enough.
  bool _cancelledSingerRequest = false;
  int _recordingStartedAtMs = 0;
  String? _pendingUploadError;
  String? _lastUploadError;
  bool _hasUploaded = false;

  String get _userId => ref.read(currentUserProvider)?.id ?? '';

  AudioEngine get _backing => ref.read(backingEngineProvider);
  AudioEngine get _preview => ref.read(previewEngineProvider);

  @override
  KaraokeState build() {
    ref.onDispose(_dispose);

    final backing = ref.watch(backingEngineProvider);
    final preview = ref.watch(previewEngineProvider);
    _subs
      ..add(backing.positions.listen((p) => positionMs.value = p.inMilliseconds))
      ..add(
        backing.durations.listen((d) {
          if (d != null && d > Duration.zero && ref.mounted) {
            state = state.copyWith(duration: d);
          }
        }),
      )
      // A preview that plays to its end clears its "playing" state.
      ..add(
        preview.completions.listen((_) {
          if (ref.mounted) state = state.copyWith(activeTakeId: null);
        }),
      );

    _pauseMusicPlayer();

    final initial = KaraokeState(
      // A joiner starts as a listener until the server says otherwise.
      role: args.startedHere ? StudioRole.producer : StudioRole.listener,
      // In solo practice there is no room to wait for.
      connected: !args.hasStudio,
      isLoading: true,
    );

    Future.microtask(() {
      if (!ref.mounted) return;
      if (args.startedHere) {
        _setSong(args.songId!);
      } else if (!args.hasStudio) {
        state = state.copyWith(
          error: 'No song selected. Please go back and select a song.',
          isLoading: false,
        );
      }
      unawaited(_attachSocket());
    });
    return initial;
  }

  /// The music player and a take would play over one another.
  void _pauseMusicPlayer() {
    final player = ref.read(playerProvider);
    if (player.isPlaying) ref.read(playerProvider.notifier).togglePlay();
  }

  void _dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _levelSub?.cancel();
    _recordTicker?.cancel();
    _listenerCountdown?.cancel();
    _saveTimer?.cancel();

    final recorder = _recorder;
    if (recorder != null) {
      // A take in flight is lost with the screen. Nothing to await here.
      recorder.cancel().whenComplete(recorder.dispose).ignore();
    }
    _leaveRoom();
    final socket = _socket;
    if (socket != null) _handlers.forEach(socket.off);
    _events.close();
    positionMs.dispose();
    metering.dispose();
  }

  // ── Room socket ──

  Future<void> _attachSocket() async {
    if (!args.hasStudio) return;
    final RoomSocket socket;
    try {
      // Not waiting for the handshake: register first, join on `connect`.
      socket = await ref.read(ensureRoomSocketProvider)();
    } on Object catch (e, st) {
      Log.error('[Karaoke] Could not get the socket', e, st);
      return;
    }
    if (!ref.mounted) return;
    _socket = socket;

    _handlers = {
      StudioEvents.connect: _onConnect,
      StudioEvents.disconnect: _onDisconnect,
      StudioEvents.joinStudioSuccess: _onJoinSuccess,
      StudioEvents.studioPresenceUpdate: _onPresence,
      StudioEvents.queueUpdated: _onQueueUpdated,
      StudioEvents.songChanged: _onSongChanged,
      StudioEvents.singerRequest: _onSingerRequest,
      StudioEvents.singerApproved: _onSingerApproved,
      StudioEvents.singerRejected: _onSingerRejected,
      StudioEvents.singerRequestCancelled: _onSingerRequestCancelled,
      StudioEvents.countdownStarted: _onCountdownStarted,
      StudioEvents.countdownCancelled: _onCountdownCancelled,
      StudioEvents.takesDiscarded: _onTakesDiscarded,
      StudioEvents.takeDeleted: _onTakeDeleted,
      StudioEvents.trackSeeked: _onTrackSeeked,
      StudioEvents.recordingStarted: _onRecordingStarted,
      StudioEvents.recordingStopped: _onRecordingStopped,
      StudioEvents.recordingSaved: _onRecordingSaved,
      StudioEvents.studioClosed: _onStudioClosed,
      for (final event in StudioEvents.errors) event: _onStudioError,
    };
    _handlers.forEach(socket.on);

    state = state.copyWith(connected: socket.connected, hasConnected: socket.connected);
    if (socket.connected) _join();
  }

  void _emit(String event, Object? data) => _socket?.emit(event, data);

  /// Joins the studio's room. Sent on every connect, so a reconnect rejoins.
  ///
  /// Only a device that picked the song claims PRODUCER. Otherwise `role` is
  /// left out so the server keeps the membership it has: sending a guessed
  /// LISTENER demoted approved singers on every rejoin.
  void _join() => _emit(StudioEvents.joinStudio, {
    'studioId': args.studioId,
    'keyPassword': ?args.keyPassword,
    if (args.startedHere) 'role': StudioRole.producer.wire,
  });

  void _onConnect(dynamic _) {
    if (!ref.mounted) return;
    state = state.copyWith(connected: true, hasConnected: true);
    _join();
  }

  void _onDisconnect(dynamic _) {
    if (ref.mounted) state = state.copyWith(connected: false);
  }

  void _onJoinSuccess(dynamic data) {
    if (!ref.mounted) return;
    final json = asJson(data);
    final info = asJson(json['data']);
    final me = _userId;
    final users = json['users'] is List
        ? (json['users'] as List).map(StudioUser.fromJson).nonNulls.toList()
        : const <StudioUser>[];
    final queue = QueueItem.listFrom(json['queue']);

    final isOwner = textField(info, 'ownerId') == me;
    final membership = users.where((u) => u.userId == me).firstOrNull?.role;
    // Owners, and whoever opened the room with a song, stay PRODUCER: the join
    // just emitted may not show in this payload yet, and a stale row would
    // demote them mid-session. A joiner trusts the server's membership: they
    // arrive with no song, so pinning them as listeners left their microphone
    // off and nothing of theirs ever reached a recording.
    final role = isOwner || args.startedHere
        ? StudioRole.producer
        : (membership ?? StudioRole.listener);

    var requests = state.singerRequests;
    if (role == StudioRole.producer) {
      // Sent on every join, so a host who reconnects keeps what came meanwhile.
      final pending = json['pendingSingerRequests'];
      requests = [
        if (pending is List)
          for (final r in pending.whereType<Map<String, dynamic>>())
            if (textField(r, 'userId') case final id?)
              SingerRequest(userId: id, userName: textField(r, 'name') ?? 'Someone'),
      ];
    }

    state = state.copyWith(
      role: role,
      hostName: textField(info, 'ownerName'),
      singerRequests: requests,
      queue: queue,
      studioRecording: json['state'] == 'RECORDING',
      participants: state.participants.isEmpty
          ? [
              for (final u in users)
                if (u.isConnected) RoomParticipant(userId: u.userId, name: u.name),
            ]
          : null,
    );

    // The rest of a multi-song pick, now that the room is joined. The server
    // refuses queue_song from a socket that isn't in it, and join_studio_success
    // comes again on every reconnect, hence the flag.
    if (args.hasStudio && args.queueSongIds.isNotEmpty && !_initialQueueSent) {
      _initialQueueSent = true;
      final queued = queue.map((q) => q.musicId).toSet();
      for (final id in args.queueSongIds.where((id) => id.isNotEmpty && !queued.contains(id))) {
        _emit(StudioEvents.queueSong, {'studioId': args.studioId, 'musicId': id});
      }
    }

    final musicId = textField(json, 'musicId');
    if (musicId != null) {
      if (musicId != _resolvedSongId) _setSong(musicId);
      _maybeAutoPlay();
      return;
    }

    if (isOwner) {
      state = state.copyWith(isLoading: false);
      _emitEvent(
        const KaraokePrompt(
          title: 'Select a Song',
          message: 'Please go back and select a song to start your session.',
          confirmText: 'Go Back',
          cancelText: 'Stay Here',
          action: PromptAction.leave,
        ),
      );
    } else if (!users.any((u) => u.isConnected && u.userId != me)) {
      state = state.copyWith(isLoading: false);
      _emitEvent(
        const KaraokePrompt(
          title: 'Room Not Active',
          message: 'This room has no active session. Please join a room that is currently live.',
          confirmText: 'Go Back',
          cancelText: 'Stay Here',
          action: PromptAction.leave,
        ),
      );
    }
  }

  void _onPresence(dynamic data) {
    if (!ref.mounted) return;
    state = state.copyWith(participants: RoomParticipant.listFromPresence(data));
  }

  void _onQueueUpdated(dynamic data) {
    if (!ref.mounted) return;
    state = state.copyWith(queue: QueueItem.listFrom(asJson(data)['queue']));
  }

  void _onSongChanged(dynamic data) {
    if (!ref.mounted) return;
    final musicId = textField(asJson(data), 'musicId');
    if (musicId == null || musicId == _resolvedSongId) return;
    // The takes belonged to the last song, and the screen stays up across the
    // switch.
    _clearTakes();
    _setSong(musicId);
  }

  void _onSingerRequest(dynamic data) {
    // Only the host answers requests.
    if (!ref.mounted || state.role != StudioRole.producer) return;
    final json = asJson(data);
    final id = textField(json, 'userId');
    if (id == null || state.singerRequests.any((r) => r.userId == id)) return;
    final name = textField(asJson(json['user']), 'name') ?? 'Someone';
    state = state.copyWith(
      singerRequests: [
        ...state.singerRequests,
        SingerRequest(userId: id, userName: name),
      ],
    );
  }

  void _onSingerApproved(dynamic data) {
    if (!ref.mounted || textField(asJson(data), 'userId') != _userId) return;
    state = state.copyWith(hasRequestedSinger: false);
    // Cancelled here, but the host still approved it: ask rather than switch
    // roles under the user.
    if (_cancelledSingerRequest) {
      _cancelledSingerRequest = false;
      _emitEvent(
        const KaraokePrompt(
          title: 'You were approved',
          message: 'The host approved your earlier request to sing. Join as a singer?',
          confirmText: 'Join',
          cancelText: 'Not now',
          action: PromptAction.becomeSinger,
        ),
      );
      return;
    }
    state = state.copyWith(role: StudioRole.singer);
    _emitEvent(
      const KaraokeNotice(
        "You're now a singer! You can add songs to the queue.",
        title: 'Approved',
        tone: NoticeTone.success,
      ),
    );
  }

  void _onSingerRejected(dynamic data) {
    if (!ref.mounted || textField(asJson(data), 'userId') != _userId) return;
    state = state.copyWith(hasRequestedSinger: false);
    // Already cancelled here: a denial of it is old news.
    if (_cancelledSingerRequest) {
      _cancelledSingerRequest = false;
      return;
    }
    _emitEvent(
      const KaraokeNotice('Your request to sing was denied by the host.', title: 'Request Denied'),
    );
  }

  void _onSingerRequestCancelled(dynamic data) {
    if (!ref.mounted) return;
    final id = textField(asJson(data), 'userId');
    state = state.copyWith(singerRequests: [...state.singerRequests.where((r) => r.userId != id)]);
  }

  void _onCountdownStarted(dynamic data) {
    // Our own countdown comes back to us too (the room includes the sender).
    if (!ref.mounted || _countdownInitiated) return;
    final seconds = asJson(data)['seconds'];
    _beginCountdown(seconds is num ? seconds.toInt() : 3);
  }

  void _onCountdownCancelled(dynamic _) {
    if (!ref.mounted) return;
    _countdownInitiated = false;
    _listenerCountdown?.cancel();
    state = state.copyWith(isCountingDown: false);
    _emitEvent(const AnnounceEvent('Countdown cancelled'));
  }

  void _onTakesDiscarded(dynamic data) {
    if (!ref.mounted) return;
    // The host discarded the round: everyone's takes are gone server-side.
    if (textField(asJson(data), 'musicId') != effectiveSongId) return;
    _clearTakes();
  }

  void _onTakeDeleted(dynamic data) {
    if (!ref.mounted) return;
    final fileId = textField(asJson(data), 'fileId');
    state = state.copyWith(takes: [...state.takes.where((t) => t.fileId != fileId)]);
  }

  void _onTrackSeeked(dynamic data) {
    if (!ref.mounted) return;
    final json = asJson(data);
    // The host's own seek was applied as they made it.
    if (textField(json, 'seekedBy') == _userId) return;
    final ms = json['positionMs'];
    if (ms is! num) return;
    unawaited(_backing.seek(Duration(milliseconds: ms.toInt())));
    positionMs.value = ms.toInt();
  }

  void _onStudioClosed(dynamic data) {
    if (!ref.mounted || _isClosingStudio) return;
    // Closed by the owner or by cleanup: stop everything and leave. The track
    // stops for everyone, since listeners hear it too and never record.
    unawaited(_stopBacking());
    if (state.isRecording) unawaited(_stopMic());
    unawaited(_preview.pause());
    _emitEvent(StudioClosedEvent(textField(asJson(data), 'message') ?? 'This studio was closed.'));
  }

  void _onRecordingStarted(dynamic data) {
    if (!ref.mounted) return;
    final performers = asJson(data)['performers'];
    state = state.copyWith(
      studioRecording: true,
      performers: [
        if (performers is List)
          for (final p in performers.whereType<Map<String, dynamic>>()) ?textField(p, 'name'),
      ],
    );
    unawaited(_startFromRoom());
  }

  /// Sing along with a take the host started: play the track, and record if
  /// this device is a singer.
  Future<void> _startFromRoom() async {
    try {
      // The host already started its own, and starting twice trips the
      // recorder.
      if (_producerStartedLocally) return;
      _recordingStartedAtMs = 0;
      // Not loaded yet: it starts on its own once it is (`_maybeAutoPlay`).
      if (state.isLoaded) await _play();
      if (!state.role.canRecord) return;
      if (await _startMic()) {
        _recordingStartedAtMs = clock.now().millisecondsSinceEpoch;
      } else {
        await _stopBacking();
        Log.error('[Karaoke] Failed to auto-start recording');
      }
    } on Object catch (e, st) {
      Log.error('[Karaoke] Error auto-starting recording', e, st);
    }
  }

  void _onRecordingStopped(dynamic _) {
    if (!ref.mounted) return;
    state = state.copyWith(studioRecording: false, performers: const []);
    unawaited(_stopFromRoom());
  }

  /// A take the room ended: stop the track, and for a singer save and send
  /// what was recorded.
  Future<void> _stopFromRoom() async {
    try {
      await _stopBacking();
      // Listeners only hear the track. A device that stopped on its own button
      // (the host) has already handled its take, or is mid-way through it.
      if (!state.role.canRecord || !state.isRecording || _stopping) return;
      final path = await _stopMic();
      await _afterTake(path);
    } on Object catch (e, st) {
      Log.error('[Karaoke] Error auto-stopping recording', e, st);
    }
  }

  void _onRecordingSaved(dynamic data) {
    if (!ref.mounted) return;
    if (textField(asJson(data), 'studioId') != args.studioId) return;
    _saveTimer?.cancel();
    _saveTimer = null;
    _resetUpload();
    // The takes are in My Recordings now; clearing them drops the take-ready
    // row so Save can't be pressed twice for the same session.
    _deleteTakeFiles(state.takes);
    state = state.copyWith(isSaving: false, takes: const []);
    _emitEvent(
      const KaraokePrompt(
        title: 'Success',
        message: 'Recording saved successfully!',
        confirmText: 'Go Back',
        cancelText: 'Stay Here',
        action: PromptAction.leave,
      ),
    );
  }

  void _onStudioError(dynamic data) {
    if (!ref.mounted) return;
    final json = asJson(data);
    final message = textField(json, 'message');
    Log.warn('[Karaoke] Studio error: $json');
    if (textField(json, 'code') == 'REQUEST_NOT_PENDING') {
      // The listener cancelled before the host answered.
      _emitEvent(
        const KaraokeNotice(
          'That person cancelled their request to sing.',
          title: 'Request withdrawn',
          tone: NoticeTone.info,
        ),
      );
    } else if (message == 'Invalid studio key') {
      _emitEvent(const InvalidKeyEvent());
    } else if (message == 'Studio has been closed') {
      _emitEvent(
        const KaraokePrompt(
          title: 'Studio Closed',
          message: 'This studio has been closed.',
          confirmText: 'Go Back',
          cancelText: 'Stay Here',
          action: PromptAction.home,
        ),
      );
    }
  }

  // ── The song ──

  /// Makes [id] the song and loads it. Anything loading for an earlier one is
  /// dropped.
  void _setSong(String id) {
    _resolvedSongId = id;
    unawaited(_loadSong(id));
  }

  Future<void> retryLoad() {
    final id = _resolvedSongId;
    if (id == null) return Future.value();
    return _loadSong(id);
  }

  Future<void> _loadSong(String id) async {
    final generation = ++_loadGeneration;
    bool stale() => !ref.mounted || generation != _loadGeneration;

    // The last song's track must not keep playing under the next one.
    if (state.isLoaded) unawaited(_stopBacking());
    state = state.copyWith(isLoading: true, error: null, isLoaded: false);

    final KaraokeSong song;
    try {
      song = await ref.read(musicRepositoryProvider).karaokeSong(id);
    } on KaraokeLoadException catch (e) {
      if (stale()) return;
      Log.warn('[Karaoke] Could not load the song: ${e.message}');
      state = state.copyWith(error: e.message, isLoading: false);
      return;
    } on Object catch (e, st) {
      Log.error('[Karaoke] Error loading song', e, st);
      if (stale()) return;
      state = state.copyWith(error: 'Failed to load song', isLoading: false);
      return;
    }
    if (stale()) return;

    state = state.copyWith(song: song, lyrics: song.lyrics, isLoading: false);

    Duration? length;
    try {
      length = await _backing.load(song.trackUrl);
    } on Object catch (e, st) {
      Log.error('[Karaoke] Could not load the backing track', e, st);
      if (!stale()) {
        _emitEvent(const KaraokeNotice('The backing track could not be loaded.'));
      }
      return;
    }
    if (stale()) return;
    state = state.copyWith(
      isLoaded: true,
      duration: length != null && length > Duration.zero
          ? length
          : Duration(milliseconds: ((song.durationSeconds ?? 0) * 1000).round()),
    );
    _maybeAutoPlay();

    // An uploaded song has only plain lyrics, spread evenly, which won't match
    // the vocal. Time them from the audio in the background; the screen keeps
    // working meanwhile.
    final aligner = ref.read(lyricsAlignerProvider);
    if (song.needsTiming && aligner != null) {
      unawaited(
        aligner
            .syncedSegments(
              songId: song.id,
              audioUrl: song.trackUrl,
              lyricText: song.lyricsText!,
              durationSec: song.durationSeconds,
              languageCode: song.language,
            )
            .then((segments) {
              if (segments == null || stale()) return;
              final timed = lyricsFromSegments(segments);
              state = state.copyWith(lyrics: timed, song: state.song?.withLyrics(timed));
            }),
      );
    }
  }

  /// A take already under way when this device loads (a late joiner, or a slow
  /// connection) starts playing as soon as the track is ready.
  void _maybeAutoPlay() {
    // During a local stop, `studioRecording` lags the room: playing now would
    // restart the track and look like a loop.
    if (_stopping) return;
    if (state.isLoaded && state.studioRecording && !state.isPlaying) {
      unawaited(_play());
    }
  }

  // ── The backing track ──

  Future<void> _play() async {
    await _backing.play();
    if (ref.mounted) state = state.copyWith(isPlaying: true);
  }

  Future<void> _stopBacking() async {
    try {
      await _backing.pause();
      await _backing.seek(Duration.zero);
    } on Object catch (e) {
      Log.warn('[Karaoke] Error stopping the backing track: $e');
    }
    if (!ref.mounted) return;
    positionMs.value = 0;
    state = state.copyWith(isPlaying: false);
  }

  /// The lyric line the track reached. The host tells the room, which keeps
  /// everyone's lyrics on the same line.
  void onLineChange(int index) {
    if (!args.startedHere || !args.hasStudio || !state.connected || !state.isPlaying) return;
    _emit(StudioEvents.syncLyrics, {'studioId': args.studioId, 'lineIndex': index});
  }

  /// Host only, and never during a take: seeking moves the track for the
  /// whole room.
  Future<void> seek(int ms) async {
    if (state.role != StudioRole.producer || state.lockedForTake) return;
    final position = Duration(milliseconds: ms);
    // Our own track first, so nothing below can keep it from moving.
    await _backing.seek(position);
    if (args.hasStudio) {
      _emit(StudioEvents.seekTrack, {'studioId': args.studioId, 'positionMs': ms});
    }
    // Only a take that's loaded can be sought.
    if (state.activeTakeId != null) {
      try {
        await _preview.seek(position);
      } on Object catch (e) {
        Log.warn('[Karaoke] Preview seek failed: $e');
      }
    }
    // No position events arrive while paused, so push the new one out or the
    // thumb snaps back on release.
    positionMs.value = ms;
  }

  // ── The microphone ──

  Future<bool> _startMic() async {
    try {
      final recorder = _recorder ??= ref.read(voiceRecorderFactoryProvider)();
      if (!await recorder.start()) return false;
      if (!ref.mounted) {
        await recorder.cancel();
        return false;
      }
      _takeClock
        ..reset()
        ..start();
      _levelSub = recorder.levels.listen((db) => metering.value = db);
      _recordTicker?.cancel();
      _recordTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (ref.mounted && state.isRecording) {
          state = state.copyWith(recordingSeconds: _takeClock.elapsed.inSeconds);
        }
      });
      state = state.copyWith(isRecording: true, recordingSeconds: 0);
      return true;
    } on Object catch (e, st) {
      Log.error('[Karaoke] Could not start recording', e, st);
      return false;
    }
  }

  /// Ends the take and returns its file, or null if nothing was captured.
  Future<String?> _stopMic() async {
    if (!state.isRecording) return null;
    final held = _takeClock.elapsed;
    if (held < minTakeDuration) {
      await Future<void>.delayed(minTakeDuration - held);
      if (!ref.mounted || !state.isRecording) return null;
    }
    _takeClock.stop();
    _recordTicker?.cancel();
    _recordTicker = null;
    unawaited(_levelSub?.cancel());
    _levelSub = null;
    final seconds = (_takeClock.elapsedMilliseconds / 1000).round();

    String? path;
    try {
      path = await _recorder?.stop();
    } on Object catch (e, st) {
      Log.error('[Karaoke] Could not stop recording', e, st);
    }
    if (!ref.mounted) return path;
    metering.value = -160;
    state = state.copyWith(isRecording: false, recordingSeconds: seconds);
    // An upload that failed mid-take is reported now it's over.
    final pending = _pendingUploadError;
    if (pending != null) {
      _pendingUploadError = null;
      _emitEvent(KaraokeNotice(pending, title: 'Upload Failed'));
    }
    return path;
  }

  // ── A take ──

  /// The room's countdown, ours or another's.
  void _beginCountdown(int seconds) {
    _listenerCountdown?.cancel();
    state = state.copyWith(isCountingDown: true, countdownSeconds: seconds);
    _emitEvent(
      AnnounceEvent(state.isPerformer ? 'Recording starts in $seconds' : 'Take starts in $seconds'),
    );
    // Performers' countdown is the overlay's; everyone else's ticks here.
    if (state.isPerformer) return;
    _listenerCountdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!ref.mounted || state.isPerformer || !state.isCountingDown) return timer.cancel();
      if (state.countdownSeconds <= 1) {
        timer.cancel();
        state = state.copyWith(isCountingDown: false);
      } else {
        state = state.copyWith(countdownSeconds: state.countdownSeconds - 1);
      }
    });
  }

  /// The record button: starts a countdown, or stops a take or the track.
  Future<void> toggleRecord() async {
    if (state.isRecording || state.isPlaying) {
      await _stopTakeFromButton();
      return;
    }
    if (!state.isLoaded) {
      _emitEvent(const KaraokeNotice('Track not loaded yet. Please wait.'));
      return;
    }
    if (_starting) return;

    if (args.hasStudio) {
      if (state.isCountingDown) return;
      // Ours, so the echo of it is ignored.
      _countdownInitiated = true;
      _beginCountdown(3);
      _emit(StudioEvents.recordingCountdown, {'studioId': args.studioId, 'seconds': 3});
    } else {
      _starting = true;
      try {
        await _startSolo();
      } finally {
        _starting = false;
      }
    }
  }

  Future<void> _stopTakeFromButton() async {
    if (_stopping) return;
    _stopping = true;
    try {
      if (args.hasStudio) {
        // Stop here at once; don't wait for the room's round trip.
        _producerStartedLocally = false;
        await _stopBacking();
        final path = await _stopMic();
        if (ref.mounted) state = state.copyWith(studioRecording: false);
        await _afterTake(path);
        try {
          await ref.read(studioRepositoryProvider).stopRecording(args.studioId!);
        } on Object catch (e) {
          Log.error('[Karaoke] Failed to tell the server the take stopped: $e');
        }
      } else {
        await _stopBacking();
        final path = await _stopMic();
        if (path != null) {
          _addTake(path);
          _emitEvent(
            const KaraokeNotice(
              'Tap Preview to listen back. This take is not saved to your recordings.',
              title: 'Take Captured',
              tone: NoticeTone.success,
            ),
          );
        }
      }
    } finally {
      _stopping = false;
    }
  }

  /// The overlay reached GO!. The host starts for real; others wait for
  /// `recording_started`.
  Future<void> onCountdownComplete() async {
    _countdownInitiated = false;
    state = state.copyWith(isCountingDown: false);
    if (state.role != StudioRole.producer || !args.hasStudio) return;
    // A re-fired timer, or the echo of our own countdown, can land while an
    // earlier start is still resolving.
    if (_starting) return;
    _starting = true;
    try {
      // Microphone first, so the audio session is settled before the track.
      _recordingStartedAtMs = 0;
      if (!await _startMic()) {
        if (!ref.mounted) return;
        // Carrying on is what made a failed mic look like a working session:
        // the track played, the room was told, the timer ran, and then the
        // take came back empty.
        state = state.copyWith(isCountingDown: false);
        _emitEvent(
          const KaraokeNotice(
            'The microphone could not be started, so this take was not recorded. Check microphone permission for Chumme and try again.',
            title: 'Recording Did Not Start',
          ),
        );
        return;
      }
      _recordingStartedAtMs = clock.now().millisecondsSinceEpoch;
      _producerStartedLocally = true;
      await _play();
      // Best effort: this is what tells everyone else a take began.
      await ref
          .read(studioRepositoryProvider)
          .startRecording(args.studioId!, musicId: effectiveSongId);
    } on Object catch (e, st) {
      Log.error('[Karaoke] Failed to start recording', e, st);
      if (ref.mounted) {
        _emitEvent(
          KaraokeNotice(e is ApiException ? e.message : 'Failed to start recording session.'),
        );
      }
    } finally {
      _starting = false;
    }
  }

  /// Host only: stops the countdown for the whole room.
  void cancelCountdown() {
    if (!args.hasStudio) return;
    _emit(StudioEvents.cancelCountdown, {'studioId': args.studioId});
    _countdownInitiated = false;
    state = state.copyWith(isCountingDown: false);
  }

  Future<void> _startSolo() async {
    if (state.activeTakeId != null) await stopPreview();
    try {
      if (!await _startMic()) {
        _emitEvent(
          const KaraokeNotice('Failed to start recording. Please check microphone permissions.'),
        );
        return;
      }
      await _play();
    } on Object catch (e, st) {
      Log.error('[Karaoke] Error starting recording session', e, st);
      await _stopBacking();
      _emitEvent(const KaraokeNotice('Failed to start recording session.'));
    }
  }

  /// What happens to a finished take: it joins the list, and in a room it is
  /// uploaded.
  Future<void> _afterTake(String? path) async {
    if (!ref.mounted) return;
    if (path == null) {
      // The recorder wasn't capturing: it had stopped, or never started.
      // Staying silent here made takes seem to vanish.
      _flushUploadError(
        'No audio was captured for that take, so there was nothing to upload. Check microphone permission for Chumme and record again.',
      );
      return;
    }
    final take = _addTake(path);
    final songId = effectiveSongId;
    if (songId == null) {
      // Nothing to file the take under; saying nothing looked like it vanished.
      _flushUploadError(
        'That take could not be sent to the studio because no song was loaded yet. Wait for the track to load, then record again.',
      );
      return;
    }
    // Not awaited: it's an S3 round trip and then the server's ack, and the
    // user may already be starting the next take.
    unawaited(_uploadTake(take, songId));
  }

  Take _addTake(String path) {
    final now = clock.now().millisecondsSinceEpoch;
    final take = Take(id: '$now', path: path, seconds: state.recordingSeconds, timestampMs: now);
    state = state.copyWith(takes: [take, ...state.takes]);
    return take;
  }

  Future<void> _uploadTake(Take take, String songId) async {
    final startedAt = _recordingStartedAtMs != 0 ? _recordingStartedAtMs : take.timestampMs;
    final fileId = await _uploadMyVoice(take.path, songId, startedAt);
    if (!ref.mounted) return;
    if (fileId == null) {
      _flushUploadError(_lastUploadError ?? 'That take failed to upload. Please record it again.');
      return;
    }
    // Keep the server's id so this take can be deleted alone.
    state = state.copyWith(
      takes: [
        for (final t in state.takes)
          if (t.id == take.id) t.copyWith(uploaded: true, fileId: fileId) else t,
      ],
    );
  }

  /// Uploads a take to S3 and confirms it to the room with `audio_chunk`, which
  /// the server files as a temporary record to merge on Save. Both halves
  /// matter: the upload alone leaves nothing to merge. Returns the file's id,
  /// or null with the reason in [_lastUploadError]. RN `useVoiceCollector`.
  Future<String?> _uploadMyVoice(String path, String songId, int timestampMs) async {
    try {
      // An empty or header-only file uploads "successfully" and merges to
      // silence, so check it captured something first.
      final size = await ref.read(takeFileSizeProvider)(path);
      if (size < minRecordingBytes) {
        throw const _UploadFailure(
          'Nothing was recorded — check your microphone permission and try again.',
        );
      }

      if (ref.mounted) {
        state = state.copyWith(
          uploadPhase: UploadPhase.uploading,
          uploadMessage: 'Uploading your voice...',
        );
      }
      final uploaded = await ref
          .read(fileUploadRepositoryProvider)
          .uploadMusic(
            File(path),
            contentType: 'audio/mp4',
            filename: path.split(RegExp(r'[/\\]')).last,
            prefix: songId,
          );

      if (_socket?.connected != true) {
        throw const _UploadFailure(
          'Lost connection to the studio, so this take was not registered. Reconnect and record again.',
        );
      }
      // Wait for the ack, so a rejected chunk fails here and not later as
      // "No audio chunks found" on Save.
      final ackError = await _sendAudioChunk(uploaded.id, songId, timestampMs);
      if (ackError != null) {
        Log.error('[Karaoke] Audio chunk rejected by the server: $ackError');
        throw _UploadFailure(ackError);
      }

      _hasUploaded = true;
      _lastUploadError = null;
      if (ref.mounted) {
        state = state.copyWith(
          uploadPhase: UploadPhase.complete,
          uploadMessage: 'Recording completed',
        );
      }
      return uploaded.id;
    } on Object catch (e, st) {
      final reason = switch (e) {
        _UploadFailure(:final message) => message,
        ApiException(:final message) => message,
        _ => 'Upload failed',
      };
      Log.error('[Karaoke] Upload failed', e, st);
      _lastUploadError = reason;
      if (ref.mounted) {
        state = state.copyWith(uploadPhase: UploadPhase.error, uploadMessage: '');
      }
      return null;
    }
  }

  /// Null once the server accepts the chunk, else why not. Every server path
  /// answers, so silence means it never landed.
  Future<String?> _sendAudioChunk(String fileId, String songId, int timestampMs) {
    final done = Completer<String?>();
    _socket!.emitWithAck(
      StudioEvents.audioChunk,
      {
        'studioId': args.studioId,
        'chunk': {'fileId': fileId},
        'userId': _userId,
        'musicId': songId,
        'timestamp': timestampMs,
      },
      (response) {
        final reply = response is List ? response.firstOrNull : response;
        final error = reply is Map ? reply['error'] : null;
        if (!done.isCompleted) done.complete(error == null ? null : '$error');
      },
    );
    return done.future.timeout(
      audioChunkAckTimeout,
      onTimeout: () =>
          'The server never confirmed your take. Check your connection and record again.',
    );
  }

  /// Reports a failed upload, but not on top of a take in progress: the
  /// failure is about the previous take, and the record light is on.
  void _flushUploadError(String message) {
    if (!ref.mounted) return;
    if (state.isRecording) {
      _pendingUploadError = message;
      return;
    }
    _emitEvent(KaraokeNotice(message, title: 'Upload Failed'));
  }

  void _resetUpload() {
    _hasUploaded = false;
    _lastUploadError = null;
    if (ref.mounted) state = state.copyWith(uploadPhase: UploadPhase.idle, uploadMessage: '');
  }

  // ── Takes ──

  void _deleteTakeFiles(Iterable<Take> takes) {
    for (final take in takes) {
      try {
        File(take.path).deleteSync();
      } on FileSystemException {
        // Already gone.
      }
    }
  }

  /// Drops every local take and the preview, as when the host discards the
  /// round or the song changes.
  void _clearTakes() {
    unawaited(_preview.pause());
    _deleteTakeFiles(state.takes);
    _resetUpload();
    state = state.copyWith(takes: const [], activeTakeId: null);
  }

  /// Host: discards every take, everyone's, for this song.
  void retake() {
    unawaited(_preview.pause());
    _deleteTakeFiles(state.takes);
    _resetUpload();
    state = state.copyWith(takes: const [], activeTakeId: null);
    // Server-side too, or Save would still merge them. `takes_discarded` then
    // resets the singers.
    final musicId = effectiveSongId;
    if (args.hasStudio && musicId != null) {
      _emit(StudioEvents.discardTakes, {'studioId': args.studioId, 'musicId': musicId});
    }
  }

  /// Host: removes the newest take only.
  void deleteLastTake() {
    final latest = state.takes.firstOrNull;
    final musicId = effectiveSongId;
    if (latest == null || latest.fileId == null || !args.hasStudio || musicId == null) return;
    if (state.activeTakeId != null) unawaited(stopPreview());
    _emit(StudioEvents.deleteTake, {
      'studioId': args.studioId,
      'musicId': musicId,
      'fileId': latest.fileId,
    });
    // Optimistic; `take_deleted` confirms it, and covers the other devices.
    _deleteTakeFiles([latest]);
    state = state.copyWith(takes: [...state.takes.where((t) => t.id != latest.id)]);
  }

  /// Plays the newest take, or the merged mix when others are recording too.
  Future<void> preview() async {
    // Mid-take there is nothing to hear yet, and "record something first"
    // with the light on reads as a broken recorder.
    if (state.isRecording) {
      _emitEvent(
        const KaraokeNotice(
          'Stop the current take first, then tap Preview.',
          title: 'Still Recording',
        ),
      );
      return;
    }

    final others = args.hasStudio
        ? state.participants.any((p) => p.userId != _userId && p.isRecording)
        : false;
    if (!others || state.role != StudioRole.producer || !args.hasStudio) {
      final latest = state.takes.firstOrNull;
      if (latest == null) {
        _emitEvent(
          const KaraokeNotice('Record something first, then tap Preview.', title: 'No Recording'),
        );
        return;
      }
      return _playTake(latest.id, latest.path);
    }

    final musicId = effectiveSongId;
    if (musicId == null) return;
    try {
      state = state.copyWith(isPreviewing: true);
      final url = await ref
          .read(studioRepositoryProvider)
          .previewRecording(args.studioId!, musicId);
      if (url == null) {
        _emitEvent(
          const KaraokeNotice('Could not generate merged preview.', title: 'Preview Failed'),
        );
      } else {
        await _playTake('merged_preview', url);
      }
    } on Object catch (e, st) {
      Log.error('[Karaoke] Preview error', e, st);
      _emitEvent(
        KaraokeNotice(
          e is ApiException ? e.message : 'Failed to generate preview.',
          title: 'Preview Error',
        ),
      );
    } finally {
      if (ref.mounted) state = state.copyWith(isPreviewing: false);
    }
  }

  Future<void> _playTake(String id, String source) async {
    try {
      await _preview.pause();
      if (state.isPlaying) await _stopBacking();
      final isRemote = source.startsWith('http://') || source.startsWith('https://');
      await _preview.load(isRemote ? source : Uri.file(source).toString());
      await _preview.play();
      if (ref.mounted) state = state.copyWith(activeTakeId: id);
    } on Object catch (e, st) {
      Log.error('[Karaoke] Error playing recording', e, st);
      _emitEvent(const KaraokeNotice('Failed to play recording'));
    }
  }

  Future<void> stopPreview() async {
    try {
      await _preview.pause();
    } on Object catch (e) {
      Log.warn('[Karaoke] Could not stop the preview: $e');
    }
    if (ref.mounted) state = state.copyWith(activeTakeId: null);
  }

  /// Re-sends the newest take after a failed upload. The file is still on the
  /// device, so the singer needn't sing again.
  Future<void> retryUpload() async {
    final latest = state.takes.firstOrNull;
    final songId = effectiveSongId;
    if (latest == null || !args.hasStudio || songId == null) {
      _flushUploadError('There is no take to resend. Please record again.');
      return;
    }
    await _uploadTake(latest, songId);
  }

  /// Host: asks the server to merge everyone's takes into one recording. The
  /// result arrives as `recording_saved`.
  Future<void> save() async {
    final song = state.song;
    if (song == null) {
      _emitEvent(const KaraokeNotice('Song information is missing.'));
      return;
    }
    if (!args.hasStudio) {
      // Merging and publishing happen on the server, so a take recorded
      // outside a room has nowhere to go.
      _emitEvent(
        const KaraokeNotice(
          'Recordings are merged and published by the studio. Start or join a collaboration room, then record to save takes to My Recordings.',
          title: 'No Room to Publish To',
        ),
      );
      return;
    }
    // A take in progress isn't in the list until it stops; "no recordings" with
    // the light on would read as it having failed.
    if (state.isRecording) {
      _emitEvent(
        const KaraokeNotice('Stop the current take first, then save.', title: 'Still Recording'),
      );
      return;
    }
    if (state.takes.isEmpty) {
      _emitEvent(
        const KaraokeNotice(
          'Please record at least one take before saving.',
          title: 'No Recordings',
        ),
      );
      return;
    }
    if (state.uploadPhase == UploadPhase.uploading) {
      _emitEvent(
        const KaraokeNotice(
          'Please wait for your voice recording to finish uploading.',
          title: 'Upload In Progress',
        ),
      );
      return;
    }
    if (state.uploadPhase == UploadPhase.error) {
      _emitEvent(
        const KaraokeNotice(
          'Your voice recording failed to upload. Please try recording again before saving.',
          title: 'Upload Failed',
        ),
      );
      return;
    }
    // A take on the device isn't one on the server: Save pressed before the
    // upload landed would 400 with "No audio chunks found".
    if (!_hasUploaded) {
      _emitEvent(
        const KaraokeNotice(
          'Your take has not finished reaching the studio. Wait a moment and try again, or record the take once more.',
          title: 'Take Not Uploaded Yet',
        ),
      );
      return;
    }

    // The id the chunks were filed under.
    final musicId = effectiveSongId ?? song.id;
    try {
      state = state.copyWith(isSaving: true);
      final job = await ref
          .read(studioRepositoryProvider)
          .saveRecording(args.studioId!, musicId, duration: state.recordingSeconds);
      if (!ref.mounted) return;

      // Zero means every audio_chunk was lost: the merge would produce nothing,
      // so fail now rather than after the timeout. A server that leaves the
      // count out falls through to the normal wait.
      if (job.chunkCount == 0) {
        state = state.copyWith(isSaving: false);
        _emitEvent(
          const KaraokeNotice(
            'The studio did not receive any of your takes, so there is nothing to merge. Check your connection and record again.',
            title: 'Nothing to Save',
          ),
        );
        return;
      }

      // Saving stays on until `recording_saved`, or this gives up.
      _saveTimer?.cancel();
      _saveTimer = Timer(saveTimeout, () {
        if (!ref.mounted) return;
        Log.warn('[Karaoke] Save timed out waiting for the socket event');
        state = state.copyWith(isSaving: false);
        _emitEvent(
          const KaraokeNotice(
            'The recording may still be processing. Check your recordings later.',
            title: 'Save Timeout',
          ),
        );
      });
    } on Object catch (e) {
      // The takes stay: clearing them on one transient error would mean
      // singing the whole song again.
      if (!ref.mounted) return;
      state = state.copyWith(isSaving: false);
      _emitEvent(KaraokeNotice(e is ApiException ? e.message : 'Failed to save recording'));
    }
  }

  // ── Singers ──

  void requestSinger() {
    if (!args.hasStudio) return;
    _cancelledSingerRequest = false;
    _emit(StudioEvents.requestSinger, {'studioId': args.studioId});
    state = state.copyWith(hasRequestedSinger: true);
  }

  /// The flag guards one race: the host approving in the instant before the
  /// server processes the cancel. That approval then asks before switching.
  void cancelSingerRequest() {
    if (args.hasStudio) _emit(StudioEvents.cancelSingerRequest, {'studioId': args.studioId});
    _cancelledSingerRequest = true;
    state = state.copyWith(hasRequestedSinger: false);
    _emitEvent(const AnnounceEvent('Request cancelled'));
  }

  /// Accepts a late approval (see [PromptAction.becomeSinger]).
  void becomeSinger() => state = state.copyWith(role: StudioRole.singer);

  void approveSinger(String userId) {
    if (!args.hasStudio) return;
    _emit(StudioEvents.approveSinger, {'studioId': args.studioId, 'userId': userId});
    state = state.copyWith(
      singerRequests: [...state.singerRequests.where((r) => r.userId != userId)],
    );
  }

  void denySinger(String userId) {
    if (!args.hasStudio) return;
    _emit(StudioEvents.denySinger, {'studioId': args.studioId, 'userId': userId});
    state = state.copyWith(
      singerRequests: [...state.singerRequests.where((r) => r.userId != userId)],
    );
  }

  // ── Queue ──

  void queueSong(String musicId) {
    if (args.hasStudio) {
      _emit(StudioEvents.queueSong, {'studioId': args.studioId, 'musicId': musicId});
    }
  }

  void removeQueued(int index) {
    if (args.hasStudio) {
      _emit(StudioEvents.removeQueuedSong, {'studioId': args.studioId, 'index': index});
    }
  }

  /// Host: moves the room on to the next queued song. The screen stays
  /// mounted: leaving it closes the host's studio.
  void playNext() {
    if (args.hasStudio) _emit(StudioEvents.playNextSong, {'studioId': args.studioId});
  }

  // ── Leaving ──

  /// Stops a take that's running, for a screen on its way out.
  void _stopTake() {
    if (state.isRecording) unawaited(_stopMic());
    unawaited(_stopBacking());
  }

  void _leaveRoom() {
    if (_left || !args.hasStudio) return;
    _left = true;
    try {
      _emit(StudioEvents.leaveStudio, {'studioId': args.studioId});
    } on Object {
      // The socket may already be gone.
    }
  }

  /// A guest leaves: the room carries on without them.
  void leave() {
    _stopTake();
    _leaveRoom();
  }

  /// The host leaves: the room closes for everyone. The server is told twice
  /// (socket and REST), as in RN.
  Future<void> closeStudio() async {
    _stopTake();
    _isClosingStudio = true;
    final id = args.studioId;
    if (id == null) return;
    try {
      _emit(StudioEvents.closeStudio, {'studioId': id});
      await ref.read(studioRepositoryProvider).close(id);
    } on Object catch (e) {
      Log.error('[Karaoke] Error closing studio: $e');
    }
  }

  void _emitEvent(KaraokeEvent event) {
    if (!_events.isClosed) _events.add(event);
  }
}

class _UploadFailure implements Exception {
  const _UploadFailure(this.message);

  final String message;
}
