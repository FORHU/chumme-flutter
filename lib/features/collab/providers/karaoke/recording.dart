part of '../karaoke_controller.dart';

/// The microphone, for one take at a time. RN `useRecordingControls`.
mixin _Microphone on _KaraokeBase, _Uploads {
  VoiceRecorder? _recorder;
  StreamSubscription<double>? _levelSub;
  Timer? _recordTicker;

  /// From `clock`, not `Stopwatch()`, so tests can move time.
  final _takeClock = clock.stopwatch();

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
}

/// Starting and stopping a take: the countdown, the record button, and solo
/// practice. RN `useLyricsRecordingCore`.
mixin _Recording on _KaraokeBase, _Playback, _Uploads, _Microphone, _Takes {
  Timer? _listenerCountdown;

  /// Set synchronously when the host starts locally, so the echoed
  /// `recording_started` doesn't start everything a second time.
  bool _producerStartedLocally = false;
  bool _starting = false;
  bool _countdownInitiated = false;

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
}
