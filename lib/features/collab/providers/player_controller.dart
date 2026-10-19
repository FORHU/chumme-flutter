import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/logging/logger.dart';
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
  final _player = AudioPlayer();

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

/// Swapped in tests, so shuffle is repeatable.
final playerRandomProvider = Provider<Random>((ref) => Random());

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
/// Not ported: the queue and position don't survive an app restart (RN
/// persists them), and playback pauses with the app, since there's no
/// background audio service yet.
final playerProvider = NotifierProvider<PlayerController, MusicPlayerState>(PlayerController.new);

class PlayerController extends Notifier<MusicPlayerState> {
  /// Bumped by every load and clear, so a load that finishes after the
  /// listener moved on doesn't start playing.
  int _generation = 0;

  AudioEngine get _engine => ref.read(audioEngineProvider);

  @override
  MusicPlayerState build() {
    final engine = ref.watch(audioEngineProvider);
    final subscriptions = [
      engine.positions.listen(_onPosition),
      engine.durations.listen(_onDuration),
      engine.completions.listen((_) => _onComplete()),
    ];
    ref.onDispose(() {
      for (final s in subscriptions) {
        s.cancel();
      }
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
      if (state.isLoaded) unawaited(_engine.play());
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
    if (!state.isLoaded) return;
    unawaited(playing ? _engine.play() : _engine.pause());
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
    unawaited(_engine.seek(clamped));
  }

  void retryLoad() {
    final track = state.currentTrack;
    if (track != null) unawaited(_load(track));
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

  Future<void> _load(Track track) async {
    final generation = ++_generation;
    // Read up front: the provider can be gone by the time a load finishes (a
    // test's container, the app closing), and `ref` can't be used then.
    final engine = _engine;
    final repo = ref.read(musicRepositoryProvider);
    bool stale() => !ref.mounted || generation != _generation;

    state = state.copyWith(
      isLoaded: false,
      hasError: false,
      position: Duration.zero,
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

      state = state.copyWith(isLoaded: true, duration: length ?? state.duration);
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
}
