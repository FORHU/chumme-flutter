import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';

import '../../../core/logging/logger.dart';
import '../data/music_models.dart';
import 'player_controller.dart';

/// [MediaControls] through `audio_service`. On Android it runs a foreground
/// service with the media notification, which is what lets the music play
/// on once the app is in the background; on iOS it fills the lock screen and
/// Control Center.
class AudioServiceMediaControls extends BaseAudioHandler implements MediaControls {
  /// The app gets one from [start]; tests make their own.
  @visibleForTesting
  AudioServiceMediaControls();

  PlayerController? _player;

  /// The listener swiped the notification away: hidden until they play again.
  bool _dismissed = false;
  bool _playing = false;

  /// Starts the service. Null, logged, when it can't: the player still works,
  /// just not in the background.
  static Future<AudioServiceMediaControls?> start() async {
    AudioSession? session;
    try {
      session = await AudioSession.instance;
      // Music, not a sound effect: on iOS this is what keeps it playing with
      // the screen locked, and on Android it asks for audio focus.
      await session.configure(const AudioSessionConfiguration.music());
    } on Object catch (e) {
      Log.warn('[Player] Could not set up the audio session: $e');
    }
    try {
      final controls = await AudioService.init(
        builder: AudioServiceMediaControls.new,
        config: const AudioServiceConfig(
          androidNotificationChannelName: 'Music',
          androidNotificationChannelDescription: 'What is playing, with its controls',
          androidNotificationIcon: 'drawable/ic_stat_music',
        ),
      );
      if (session != null) {
        controls.pauseOn(
          becomingNoisy: session.becomingNoisyEventStream,
          interruptions: session.interruptionEventStream,
        );
      }
      return controls;
    } on Object catch (e) {
      Log.warn('[Player] Lock-screen controls unavailable: $e');
      return null;
    }
  }

  /// A call, another app's audio, or headphones coming out pause the music.
  /// It doesn't resume by itself after: on Android 12 and later, a paused
  /// service may not come back to the foreground without the listener.
  /// Both live as long as the app, like the service.
  @visibleForTesting
  void pauseOn({
    required Stream<void> becomingNoisy,
    required Stream<AudioInterruptionEvent> interruptions,
  }) {
    becomingNoisy.listen((_) => _player?.pause());
    interruptions.listen((event) {
      // Android lowers the volume itself for a duck.
      if (event.begin && event.type != AudioInterruptionType.duck) _player?.pause();
    });
  }

  @override
  void attach(PlayerController? player) => _player = player;

  @override
  void show(MusicPlayerState state) {
    final track = state.currentTrack;
    _playing = state.isPlaying && !state.hasError;
    if (_playing) _dismissed = false;
    if (track == null || _dismissed) {
      _publish(PlaybackState(processingState: AudioProcessingState.idle));
      return;
    }

    final item = _item(track, state);
    final shown = mediaItem.value;
    if (shown == null ||
        shown.id != item.id ||
        shown.duration != item.duration ||
        shown.album != item.album) {
      mediaItem.add(item);
    }

    final hasNext = state.queue.isNotEmpty;
    _publish(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          _playing ? MediaControl.pause : MediaControl.play,
          if (hasNext) MediaControl.skipToNext,
        ],
        androidCompactActionIndices: [0, 1, if (hasNext) 2],
        systemActions: const {MediaAction.seek},
        processingState: state.hasError
            ? AudioProcessingState.error
            : state.isLoaded || state.isCued
            ? AudioProcessingState.ready
            : AudioProcessingState.loading,
        playing: _playing,
        updatePosition: state.position,
      ),
    );
  }

  /// Only real changes. Position ticks arrive several times a second, and
  /// the platform moves the seek bar on its own between them, so a new
  /// position is only sent when it jumps (a seek, a new track).
  void _publish(PlaybackState next) {
    final last = playbackState.value;
    final same =
        last.processingState == next.processingState &&
        last.playing == next.playing &&
        last.controls.length == next.controls.length &&
        last.controls.indexed.every((c) => c.$2.action == next.controls[c.$1].action) &&
        (last.position - next.updatePosition).abs() < const Duration(seconds: 1);
    if (!same) playbackState.add(next);
  }

  MediaItem _item(Track track, MusicPlayerState state) {
    final cover = track.coverUrl;
    return MediaItem(
      id: track.id,
      title: track.title,
      artist: track.artistName,
      album: track.albumName ?? state.activePlaylistName,
      artUri: cover == null ? null : Uri.tryParse(cover),
      duration: state.duration > Duration.zero ? state.duration : null,
    );
  }

  @override
  Future<void> play() async => _player?.play();

  @override
  Future<void> pause() async => _player?.pause();

  @override
  Future<void> seek(Duration position) async => _player?.seekTo(position);

  @override
  Future<void> skipToNext() async => _player?.playNext();

  @override
  Future<void> skipToPrevious() async => _player?.playPrevious();

  /// The notification was swiped away (only possible while paused): pause
  /// and let the service end. The mini player still has the track.
  @override
  Future<void> stop() async {
    _dismissed = true;
    _player?.pause();
    _publish(PlaybackState(processingState: AudioProcessingState.idle));
  }

  /// Swiped out of recents: the music plays on if it's playing, as in other
  /// music apps; a paused player has nothing left to show.
  @override
  Future<void> onTaskRemoved() async {
    if (!_playing) await stop();
  }
}
