import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/logging/logger.dart';
import '../../../core/storage/storage_keys.dart';
import '../data/music_models.dart';
import '../data/music_repository.dart';
import 'liked_songs.dart';

/// The part of an audio player the music player uses. Lets tests run without
/// the platform player.
abstract interface class AudioEngine {
  /// Loads [url] and returns its length, if the source says.
  Future<Duration?> load(String url);

  /// Starts or resumes. Returns once playback has started, not finished.
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Stream<Duration> get positions;
  Stream<Duration?> get durations;

  /// Fires when a track plays to its end.
  Stream<void> get completions;
  Future<void> dispose();
}

class JustAudioEngine implements AudioEngine {
  // Calls and unplugged headphones pause through [MediaControls], so the
  // player's state hears about it; just_audio would pause behind its back.
  final _player = AudioPlayer(handleInterruptions: false);

  @override
  Future<Duration?> load(String url) => _player.setUrl(url);

  @override
  Future<void> play() async {
    // just_audio's play() completes when playback stops, so don't wait on it.
    unawaited(_player.play().catchError((Object e) => Log.warn('[Player] Playback failed: $e')));
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Stream<Duration> get positions => _player.positionStream;

  @override
  Stream<Duration?> get durations => _player.durationStream;

  @override
  Stream<void> get completions =>
      _player.processingStateStream.where((s) => s == ProcessingState.completed);

  @override
  Future<void> dispose() => _player.dispose();
}

/// One engine for the whole app: a second player would play over the first.
final audioEngineProvider = Provider<AudioEngine>((ref) {
  final engine = JustAudioEngine();
  ref.onDispose(engine.dispose);
  return engine;
});

/// The phone's own controls for the music: the Android media notification,
/// the lock screen, Control Center, headset and car buttons. They show the
/// player's state, and presses come back as calls on [PlayerController].
abstract interface class MediaControls {
  /// Where presses go. Null when the player is gone.
  void attach(PlayerController? player);

  /// Shows [state] on the controls.
  void show(MusicPlayerState state);
}

/// Set in `main` once the platform service is up. Null in tests, and when
/// the service couldn't start: music then plays only while the app is open.
final mediaControlsProvider = Provider<MediaControls?>((ref) => null);

/// Swapped in tests, so shuffle is repeatable.
final playerRandomProvider = Provider<Random>((ref) => Random());

/// Where the player keeps its queue and place between runs. Swapped for an
/// in-memory one in tests.
abstract interface class PlayerSessionStore {
  Future<String?> read();
  Future<void> write(String session);
}

class PrefsPlayerSessionStore implements PlayerSessionStore {
  final _prefs = SharedPreferencesAsync();

  @override
  Future<String?> read() => _prefs.getString(StorageKeys.playerSession);

  @override
  Future<void> write(String session) => _prefs.setString(StorageKeys.playerSession, session);
}

final playerSessionStoreProvider = Provider<PlayerSessionStore>((ref) => PrefsPlayerSessionStore());

/// The shortest gap between two saves. Position ticks arrive several times a
/// second, so each save carries the newest state instead. Zero in tests.
final playerSaveIntervalProvider = Provider<Duration>((ref) => const Duration(seconds: 1));

enum PlayerRepeat { off, all, one }

class MusicPlayerState {
  const MusicPlayerState({
    this.currentTrack,
    this.queue = const [],
    this.history = const [],
    this.isPlaying = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.isShuffled = false,
    this.repeatMode = PlayerRepeat.off,
    this.isLoaded = false,
    this.hasError = false,
    this.isCued = false,
    this.activePlaylistId,
    this.activePlaylistName,
  });

  final Track? currentTrack;

  /// Up next, in order.
  final List<Track> queue;

  /// Played tracks, oldest first. The back-stack for "previous", not a log.
  final List<Track> history;
  final bool isPlaying;
  final Duration position;
  final Duration duration;
  final bool isShuffled;
  final PlayerRepeat repeatMode;

  /// The audio is ready to play.
  final bool isLoaded;
  final bool hasError;

  /// Restored from the last run and not loaded yet: it loads, from
  /// [position], when it's played. Nothing is loading meanwhile.
  final bool isCued;
  final String? activePlaylistId;
  final String? activePlaylistName;

  double get progress => duration.inMilliseconds <= 0
      ? 0
      : (position.inMilliseconds / duration.inMilliseconds).clamp(0, 1);

  MusicPlayerState copyWith({
    Track? currentTrack,
    List<Track>? queue,
    List<Track>? history,
    bool? isPlaying,
    Duration? position,
    Duration? duration,
    bool? isShuffled,
    PlayerRepeat? repeatMode,
    bool? isLoaded,
    bool? hasError,
    bool? isCued,
    String? activePlaylistId,
    String? activePlaylistName,
  }) => MusicPlayerState(
    currentTrack: currentTrack ?? this.currentTrack,
    queue: queue ?? this.queue,
    history: history ?? this.history,
    isPlaying: isPlaying ?? this.isPlaying,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    isShuffled: isShuffled ?? this.isShuffled,
    repeatMode: repeatMode ?? this.repeatMode,
    isLoaded: isLoaded ?? this.isLoaded,
    hasError: hasError ?? this.hasError,
    isCued: isCued ?? this.isCued,
    activePlaylistId: activePlaylistId ?? this.activePlaylistId,
    activePlaylistName: activePlaylistName ?? this.activePlaylistName,
  );
}

/// What's playing, what's next, and the audio engine under it. Port of RN
/// `stores/usePlayerStore.ts` and `hooks/useMusicPlayer.ts`, which are one
/// thing here.
///
/// Not auto-disposed: music keeps playing when the screen that started it is
/// gone, like RN's root-mounted engine.
///
/// The track, queue, history and place are saved per account and come back
/// on the next run, paused, as RN persists them. The restored track loads
/// only when it's played, so opening the app doesn't count a play.
///
/// [MediaControls] mirror it outside the app. On Android they're also what
/// keeps the music playing in the background.
final playerProvider = NotifierProvider<PlayerController, MusicPlayerState>(PlayerController.new);

class PlayerController extends Notifier<MusicPlayerState> {
  /// Bumped by every load and clear, so a load that finishes after the
  /// listener moved on doesn't start playing.
  int _generation = 0;

  /// Whose player this is. Saves go under it, and only its own save is
  /// restored.
  String? _userId;

  /// False until the saved session has been read: saving before then would
  /// overwrite it with an empty player.
  bool _restored = false;
  Timer? _saveTimer;
  String? _lastSaved;

  AudioEngine get _engine => ref.read(audioEngineProvider);

  @override
  MusicPlayerState build() {
    final engine = ref.watch(audioEngineProvider);
    final controls = ref.watch(mediaControlsProvider);
    final subscriptions = [
      engine.positions.listen(_onPosition),
      engine.durations.listen(_onDuration),
      engine.completions.listen((_) => _onComplete()),
    ];
    controls?.attach(this);
    ref.onDispose(() {
      for (final s in subscriptions) {
        s.cancel();
      }
      _saveTimer?.cancel();
      _saveTimer = null;
      controls?.attach(null);
    });
    ref.listen<String?>(
      currentUserProvider.select((u) => u?.id),
      _onUserChanged,
      fireImmediately: true,
    );
    listenSelf((_, next) {
      _scheduleSave();
      controls?.show(next);
    });
    return const MusicPlayerState();
  }

  /// Plays [track], with [queue] (a playlist, the library) as what follows it.
  ///
  /// The queue is rebuilt around the track: everything after it, then
  /// everything before, so the whole list plays through.
  void setTrack(Track track, {List<Track>? queue, String? playlistId, String? playlistName}) {
    final previous = state.currentTrack;
    final newPlaylist =
        playlistId != null && playlistId.isNotEmpty && playlistId != state.activePlaylistId;

    state = MusicPlayerState(
      currentTrack: track,
      queue: _queueAround(track, queue),
      history: newPlaylist ? const [] : [...state.history, ?previous],
      isPlaying: true,
      isShuffled: state.isShuffled,
      repeatMode: state.repeatMode,
      activePlaylistId: playlistId != null && playlistId.isNotEmpty
          ? playlistId
          : state.activePlaylistId,
      activePlaylistName: playlistName != null && playlistName.isNotEmpty
          ? playlistName
          : state.activePlaylistName,
    );
    unawaited(_load(track));
  }

  void playNext() {
    final queue = state.queue;
    if (queue.isEmpty) return;
    final index = _pickIndex(queue);
    final next = queue[index];
    _advance(next, [...queue.sublist(0, index), ...queue.sublist(index + 1)]);
  }

  void playPrevious() {
    final history = state.history;
    final current = state.currentTrack;
    if (history.isEmpty) {
      // Nothing before it: restart this one.
      seekTo(Duration.zero);
      state = state.copyWith(isPlaying: true);
      _start();
      return;
    }
    final previous = history.last;
    state = MusicPlayerState(
      currentTrack: previous,
      queue: [?current, ...state.queue],
      history: history.sublist(0, history.length - 1),
      isPlaying: true,
      isShuffled: state.isShuffled,
      repeatMode: state.repeatMode,
      activePlaylistId: state.activePlaylistId,
      activePlaylistName: state.activePlaylistName,
    );
    unawaited(_load(previous));
  }

  void togglePlay() {
    if (state.currentTrack == null) return;
    final playing = !state.isPlaying;
    state = state.copyWith(isPlaying: playing);
    if (playing) {
      _start();
    } else if (state.isLoaded) {
      unawaited(_engine.pause());
    }
  }

  /// For controls that say which they want, unlike the app's one button.
  void play() {
    if (!state.isPlaying) togglePlay();
  }

  void pause() {
    if (state.isPlaying) togglePlay();
  }

  /// Halts playback and rewinds. The track stays loaded, so the mini player
  /// can still restart it.
  void stop() {
    if (state.currentTrack == null) return;
    state = state.copyWith(isPlaying: false, position: Duration.zero);
    unawaited(_engine.pause());
    unawaited(_engine.seek(Duration.zero));
  }

  /// Unloads the track entirely, hiding the mini player. [removeId] also
  /// strips that track from the queue and history: for content that no
  /// longer exists, like a deleted playlist's songs.
  void clearTrack({String? removeId}) {
    _generation++;
    unawaited(_engine.pause());
    state = MusicPlayerState(
      queue: removeId == null ? state.queue : [...state.queue.where((t) => t.id != removeId)],
      history: removeId == null ? state.history : [...state.history.where((t) => t.id != removeId)],
      isShuffled: state.isShuffled,
      repeatMode: state.repeatMode,
    );
  }

  void toggleShuffle() => state = state.copyWith(isShuffled: !state.isShuffled);

  void toggleRepeat() => state = state.copyWith(
    repeatMode: switch (state.repeatMode) {
      PlayerRepeat.off => PlayerRepeat.all,
      PlayerRepeat.all => PlayerRepeat.one,
      PlayerRepeat.one => PlayerRepeat.off,
    },
  );

  void seekTo(Duration position) {
    final clamped = position < Duration.zero ? Duration.zero : position;
    state = state.copyWith(position: clamped);
    // A cued track has nothing in the engine yet; it starts from here.
    if (!state.isCued) unawaited(_engine.seek(clamped));
  }

  /// Tries the track again, from where the failed load would have started.
  void retryLoad() {
    final track = state.currentTrack;
    if (track != null) unawaited(_load(track, from: state.position));
  }

  // ── Queue ──

  void addToQueue(Track track) => state = state.copyWith(queue: [...state.queue, track]);

  /// Plays [track] after the current one. With nothing playing, starts it.
  void playTrackNext(Track track) {
    if (state.currentTrack == null) {
      setTrack(track, queue: [track]);
    } else {
      state = state.copyWith(queue: [track, ...state.queue]);
    }
  }

  /// A song that no longer exists (deleted): unloaded if it's the one playing,
  /// and taken out of the queue and history either way.
  void forget(String trackId) {
    if (state.currentTrack?.id == trackId) {
      clearTrack(removeId: trackId);
      return;
    }
    state = state.copyWith(
      queue: [...state.queue.where((t) => t.id != trackId)],
      history: [...state.history.where((t) => t.id != trackId)],
    );
  }

  void removeFromQueue(int index) {
    if (index < 0 || index >= state.queue.length) return;
    state = state.copyWith(queue: [...state.queue]..removeAt(index));
  }

  /// Puts [track] back into the queue at [index] (Undo after a remove).
  void insertIntoQueue(int index, Track track) {
    final queue = [...state.queue];
    queue.insert(index.clamp(0, queue.length), track);
    state = state.copyWith(queue: queue);
  }

  /// Moves the row at [oldIndex] to [newIndex], its place in the finished
  /// list: what `ReorderableListView.onReorderItem` reports.
  void reorderQueue(int oldIndex, int newIndex) {
    final queue = [...state.queue];
    if (oldIndex < 0 || oldIndex >= queue.length) return;
    final target = newIndex.clamp(0, queue.length - 1);
    if (target == oldIndex) return;
    queue.insert(target, queue.removeAt(oldIndex));
    state = state.copyWith(queue: queue);
  }

  void clearQueue() => state = state.copyWith(queue: const []);

  // ── Engine ──

  /// Plays the loaded track, or loads a cued one from its saved place.
  void _start() {
    if (state.isCued) {
      unawaited(_load(state.currentTrack!, from: state.position));
    } else if (state.isLoaded) {
      unawaited(_engine.play());
    }
  }

  void _advance(Track next, List<Track> remaining) {
    final current = state.currentTrack;
    state = MusicPlayerState(
      currentTrack: next,
      queue: remaining,
      history: [...state.history, ?current],
      isPlaying: true,
      isShuffled: state.isShuffled,
      repeatMode: state.repeatMode,
      activePlaylistId: state.activePlaylistId,
      activePlaylistName: state.activePlaylistName,
    );
    unawaited(_load(next));
  }

  /// Weighted shuffle: liked tracks are three times as likely. In order,
  /// it's the head of the queue.
  int _pickIndex(List<Track> queue) {
    if (!state.isShuffled) return 0;
    final liked = ref.read(likedIdsProvider);
    final weights = [for (final t in queue) liked.contains(t.id) ? 3 : 1];
    var roll = ref.read(playerRandomProvider).nextDouble() * weights.fold(0, (a, b) => a + b);
    for (final (i, w) in weights.indexed) {
      roll -= w;
      if (roll <= 0) return i;
    }
    return queue.length - 1;
  }

  List<Track> _queueAround(Track track, List<Track>? tracks) {
    if (tracks == null || tracks.isEmpty) return const [];
    final index = tracks.indexWhere((t) => t.id == track.id);
    if (index < 0) return tracks.where((t) => t.id != track.id).toList();
    return [...tracks.sublist(index + 1), ...tracks.sublist(0, index)];
  }

  /// Loads [track] and plays it if the listener wants it playing. [from] is
  /// where a restored track was left; it starts from the top when that's
  /// its end.
  Future<void> _load(Track track, {Duration from = Duration.zero}) async {
    final generation = ++_generation;
    // Read up front: the provider can be gone by the time a load finishes (a
    // test's container, the app closing), and `ref` can't be used then.
    final engine = _engine;
    final repo = ref.read(musicRepositoryProvider);
    bool stale() => !ref.mounted || generation != _generation;

    state = state.copyWith(
      isLoaded: false,
      hasError: false,
      isCued: false,
      position: from,
      duration: _known(track),
    );

    try {
      await engine.pause();
      // HLS first, as RN does; the file is the fallback. Asking for the
      // stream is also what counts a play, server-side.
      final stream = await repo.streamUrl(track.id);
      if (stale()) return;

      Duration? length;
      Object? failure;
      var loaded = false;
      for (final url in [?stream, ?track.fileUrl]) {
        try {
          length = await engine.load(url);
          loaded = true;
          break;
        } on Object catch (e) {
          failure = e;
          if (stale()) return;
        }
      }
      if (stale()) return;
      if (!loaded) throw failure ?? StateError('${track.title} has no audio file');

      final end = length ?? state.duration;
      final resume =
          from > Duration.zero && (end <= Duration.zero || from < end - const Duration(seconds: 1))
          ? from
          : Duration.zero;
      if (resume > Duration.zero) {
        await engine.seek(resume);
        if (stale()) return;
      }
      state = state.copyWith(isLoaded: true, duration: length ?? state.duration, position: resume);
      if (state.isPlaying) await engine.play();
    } on Object catch (e) {
      if (stale()) return;
      Log.warn('[Player] Could not load ${track.id}: $e');
      state = state.copyWith(isLoaded: false, hasError: true);
    }
  }

  Duration _known(Track track) {
    final seconds = track.durationSeconds;
    return seconds == null ? Duration.zero : Duration(milliseconds: (seconds * 1000).round());
  }

  void _onPosition(Duration position) {
    // Before the load finishes these belong to the track that just ended.
    if (!state.isLoaded || state.currentTrack == null) return;
    state = state.copyWith(position: position);
  }

  void _onDuration(Duration? duration) {
    if (duration == null || !state.isLoaded) return;
    state = state.copyWith(duration: duration);
  }

  void _onComplete() {
    if (!state.isLoaded || !state.isPlaying || state.currentTrack == null) return;
    switch (state.repeatMode) {
      case PlayerRepeat.one:
        seekTo(Duration.zero);
        unawaited(_engine.play());
      case PlayerRepeat.all:
        if (state.queue.isNotEmpty) {
          playNext();
        } else if (state.history.isNotEmpty) {
          // Reached the end of the list: go round again from its first track.
          final all = [...state.history, state.currentTrack!];
          _advance(all.first, all.sublist(1));
          state = state.copyWith(history: const []);
        } else {
          seekTo(Duration.zero);
          unawaited(_engine.play());
        }
      case PlayerRepeat.off:
        state = state.copyWith(isPlaying: false);
    }
  }

  // ── Saved session ──

  /// Another account gets an empty player, not the last one's queue, and
  /// then its own saved session.
  void _onUserChanged(String? previous, String? next) {
    _userId = next;
    _restored = false;
    _saveTimer?.cancel();
    _saveTimer = null;
    _lastSaved = null;
    if (previous != null) {
      _generation++;
      unawaited(_engine.pause());
      state = const MusicPlayerState();
    }
    if (next != null) Future.microtask(() => _restore(next));
  }

  /// Puts back what [userId] had last run: paused and cued, so the track
  /// loads when it's played. Like RN, a track the listener already started
  /// isn't replaced.
  Future<void> _restore(String userId) async {
    String? saved;
    try {
      saved = await ref.read(playerSessionStoreProvider).read();
    } on Object catch (e) {
      Log.warn('[Player] Could not read the saved queue: $e');
    }
    if (!ref.mounted || _userId != userId) return;
    if (state.currentTrack == null && state.queue.isEmpty) {
      if (saved != null) {
        try {
          final restored = _decodeSession(jsonDecode(saved) as Json, userId);
          if (restored != null) state = restored;
        } on Object catch (e) {
          Log.warn('[Player] Ignoring a saved queue it cannot read: $e');
        }
      }
      // Already on disk, or nothing worth keeping: not written back until it
      // changes, so a new account doesn't wipe the last one's save unasked.
      _lastSaved = jsonEncode(_encodeSession(state, userId));
    }
    _restored = true;
    _scheduleSave();
  }

  void _scheduleSave() {
    if (!_restored || _saveTimer != null) return;
    _saveTimer = Timer(ref.read(playerSaveIntervalProvider), _save);
  }

  void _save() {
    _saveTimer = null;
    final userId = _userId;
    if (!ref.mounted || !_restored || userId == null) return;
    final session = jsonEncode(_encodeSession(state, userId));
    if (session == _lastSaved) return;
    _lastSaved = session;
    ref.read(playerSessionStoreProvider).write(session).catchError((Object e) {
      _lastSaved = null;
      Log.warn('[Player] Could not save the queue: $e');
    });
  }

  /// RN's `partialize`, plus whose it is.
  Json _encodeSession(MusicPlayerState s, String userId) => {
    'userId': userId,
    'currentTrack': s.currentTrack?.toStoredJson(),
    'queue': [for (final t in s.queue) t.toStoredJson()],
    'history': [for (final t in s.history) t.toStoredJson()],
    'positionMs': s.position.inMilliseconds,
    'isShuffled': s.isShuffled,
    'repeatMode': s.repeatMode.name,
    'activePlaylistId': s.activePlaylistId,
    'activePlaylistName': s.activePlaylistName,
  };

  /// Null when it's someone else's.
  MusicPlayerState? _decodeSession(Json saved, String userId) {
    if (saved['userId'] != userId) return null;
    List<Track> tracks(Object? list) => [
      for (final t in list as List? ?? const []) Track.fromStoredJson(t as Json),
    ];
    final current = saved['currentTrack'] == null
        ? null
        : Track.fromStoredJson(saved['currentTrack'] as Json);
    return MusicPlayerState(
      currentTrack: current,
      queue: tracks(saved['queue']),
      history: tracks(saved['history']),
      position: current == null
          ? Duration.zero
          : Duration(milliseconds: (saved['positionMs'] as num? ?? 0).toInt()),
      duration: current == null ? Duration.zero : _known(current),
      isShuffled: saved['isShuffled'] == true,
      repeatMode: PlayerRepeat.values.asNameMap()[saved['repeatMode']] ?? PlayerRepeat.off,
      isCued: current != null,
      activePlaylistId: saved['activePlaylistId'] as String?,
      activePlaylistName: saved['activePlaylistName'] as String?,
    );
  }
}
