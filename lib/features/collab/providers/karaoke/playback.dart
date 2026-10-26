part of '../karaoke_controller.dart';

/// The song and its backing track: loading, playing, stopping and seeking.
mixin _Playback on _KaraokeBase {
  int _loadGeneration = 0;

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
}
