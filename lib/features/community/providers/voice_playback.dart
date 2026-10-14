import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/logging/logger.dart';

/// The part of an audio player voice notes use. Lets tests run without the
/// platform player.
abstract interface class VoicePlayer {
  /// Loads [url] and returns its length, if the file says.
  Future<Duration?> load(String url);

  /// Starts or resumes. Returns once playback has started, not finished.
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Stream<Duration> get positions;

  /// Fires when a clip plays to its end.
  Stream<void> get completions;
  Future<void> dispose();
}

class JustAudioVoicePlayer implements VoicePlayer {
  final _player = AudioPlayer();

  @override
  Future<Duration?> load(String url) => _player.setUrl(url);

  @override
  Future<void> play() async {
    // just_audio's play() completes when playback stops, so don't wait on it.
    unawaited(
      _player.play().catchError((Object e) => Log.warn('[VoicePlayer] Playback failed: $e')),
    );
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Stream<Duration> get positions => _player.positionStream;

  @override
  Stream<void> get completions =>
      _player.processingStateStream.where((s) => s == ProcessingState.completed);

  @override
  Future<void> dispose() => _player.dispose();
}

final voicePlayerFactoryProvider = Provider<VoicePlayer Function()>(
  (ref) => JustAudioVoicePlayer.new,
);

enum VoiceStatus { loading, playing, paused, failed }

/// What the one player is doing, and for which message.
class VoicePlaybackState {
  const VoicePlaybackState({
    this.messageId,
    this.status = VoiceStatus.paused,
    this.position = Duration.zero,
    this.duration,
  });

  /// The clip loaded in the player. Every other bubble is idle.
  final String? messageId;
  final VoiceStatus status;
  final Duration position;

  /// From the file. The bubble falls back to the message's own duration.
  final Duration? duration;

  VoicePlaybackState copyWith({VoiceStatus? status, Duration? position, Duration? duration}) =>
      VoicePlaybackState(
        messageId: messageId,
        status: status ?? this.status,
        position: position ?? this.position,
        duration: duration ?? this.duration,
      );
}

/// Voice-note playback for the open chat room. Port of the player inside RN
/// `components/ui/VoiceMessageBubble.tsx`, with one change: RN gives every
/// bubble its own player, so two clips could talk over each other. Here
/// there's one, and playing a clip stops the last.
///
/// Disposed with the last bubble, which releases the player. Pausing when the
/// room is hidden (another tab, app in background) is the screen's job, since
/// a tab switch keeps the room mounted.
final voicePlaybackProvider = NotifierProvider.autoDispose<VoicePlayback, VoicePlaybackState>(
  VoicePlayback.new,
);

class VoicePlayback extends Notifier<VoicePlaybackState> {
  VoicePlayer? _player;
  final _subscriptions = <StreamSubscription<void>>[];

  /// Bumped by every load and pause, so a load that finishes after the reader
  /// moved on doesn't start playing.
  int _generation = 0;

  @override
  VoicePlaybackState build() {
    ref.onDispose(() {
      for (final s in _subscriptions) {
        s.cancel();
      }
      _player?.dispose();
    });
    return const VoicePlaybackState();
  }

  VoicePlayer get _p => _player ??= _create();

  VoicePlayer _create() {
    final player = ref.read(voicePlayerFactoryProvider)();
    _subscriptions
      ..add(player.positions.listen(_onPosition))
      ..add(player.completions.listen((_) => _onComplete()));
    return player;
  }

  /// Play / pause button on [messageId]'s bubble.
  Future<void> toggle(String messageId, String url) async {
    if (state.messageId == messageId) {
      switch (state.status) {
        case VoiceStatus.playing:
          return pause();
        case VoiceStatus.paused:
          state = state.copyWith(status: VoiceStatus.playing);
          return _p.play();
        case VoiceStatus.loading:
          return;
        case VoiceStatus.failed:
          break; // Retry: load again below.
      }
    }

    final generation = ++_generation;
    state = VoicePlaybackState(messageId: messageId, status: VoiceStatus.loading);
    try {
      await _p.pause();
      final duration = await _p.load(url);
      if (generation != _generation || !ref.mounted) return;
      state = state.copyWith(status: VoiceStatus.playing, duration: duration);
      await _p.play();
    } catch (e) {
      if (generation != _generation || !ref.mounted) return;
      Log.warn('[VoicePlayback] Couldn’t load $url: $e');
      state = VoicePlaybackState(messageId: messageId, status: VoiceStatus.failed);
    }
  }

  /// Pauses whatever is playing, or abandons a load in flight.
  Future<void> pause() async {
    switch (state.status) {
      case VoiceStatus.playing:
        state = state.copyWith(status: VoiceStatus.paused);
        await _player?.pause();
      case VoiceStatus.loading:
        _generation++;
        state = const VoicePlaybackState();
        await _player?.pause();
      case VoiceStatus.paused || VoiceStatus.failed:
        return;
    }
  }

  /// Jumps to [fraction] (0–1) of the clip loaded for [messageId].
  Future<void> seek(String messageId, double fraction, Duration fallbackDuration) async {
    final s = state;
    if (s.messageId != messageId) return;
    if (s.status == VoiceStatus.loading || s.status == VoiceStatus.failed) return;
    final total = s.duration ?? fallbackDuration;
    final position = total * fraction.clamp(0.0, 1.0);
    state = s.copyWith(position: position);
    await _p.seek(position);
  }

  void _onPosition(Duration position) {
    if (state.messageId == null || state.status == VoiceStatus.loading) return;
    state = state.copyWith(position: position);
  }

  /// Rewinds, so the next tap replays the clip instead of doing nothing.
  void _onComplete() {
    if (state.messageId == null) return;
    state = state.copyWith(status: VoiceStatus.paused, position: Duration.zero);
    _p
      ..pause()
      ..seek(Duration.zero);
  }
}
