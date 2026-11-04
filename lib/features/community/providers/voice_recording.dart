import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../../core/logging/logger.dart';

/// The part of a microphone recorder voice notes use. Lets tests run without
/// the platform plugin.
abstract interface class VoiceRecorder {
  /// Starts a take. False, recording nothing, if the microphone isn't allowed.
  Future<bool> start();

  /// Input level in dBFS (about -160 to 0) while a take runs.
  Stream<double> get levels;

  /// Ends the take and returns its file, or null if there is none.
  Future<String?> stop();

  /// Ends the take and deletes the file.
  Future<void> cancel();
  Future<void> dispose();
}

/// AAC in an `.m4a`, which RN's `HIGH_QUALITY` preset also writes. The server
/// and `just_audio` both take it.
class RecordVoiceRecorder implements VoiceRecorder {
  final _recorder = AudioRecorder();

  @override
  Future<bool> start() async {
    // Asks the first time; a refusal stays refused until Settings.
    if (!await _recorder.hasPermission()) return false;
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/voice-${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    return true;
  }

  @override
  Stream<double> get levels =>
      _recorder.onAmplitudeChanged(const Duration(milliseconds: 100)).map((a) => a.current);

  @override
  Future<String?> stop() => _recorder.stop();

  @override
  Future<void> cancel() => _recorder.cancel();

  @override
  Future<void> dispose() => _recorder.dispose();
}

final voiceRecorderFactoryProvider = Provider<VoiceRecorder Function()>(
  (ref) => RecordVoiceRecorder.new,
);

/// A finished recording, ready to upload.
class VoiceTake {
  const VoiceTake({required this.path, required this.duration, required this.waveform});

  final String path;

  /// Whole seconds, at least 1, like RN.
  final int duration;
  final List<double> waveform;

  /// Not worth keeping once it's sent or abandoned.
  void discard() {
    try {
      // Sync: a few KB in the temp dir, and it keeps this off the event loop
      // so widget tests under fake time can finish.
      File(path).deleteSync();
    } on FileSystemException {
      // Already gone.
    }
  }
}

/// RN `maxDurationMs` for the chat composer.
const voiceNoteMaxDuration = Duration(seconds: 5);

/// Android's MediaRecorder throws on `stop` before it has written a frame, so
/// a quick tap-tap would lose the take. RN holds the recorder open this long.
const voiceNoteMinDuration = Duration(milliseconds: 700);

enum VoiceRecordingStatus { idle, starting, recording }

class VoiceRecordingState {
  const VoiceRecordingState({this.status = VoiceRecordingStatus.idle, this.remaining});

  final VoiceRecordingStatus status;

  /// Time left before the take stops itself, while recording.
  final Duration? remaining;

  bool get isRecording => status == VoiceRecordingStatus.recording;

  /// The mic button is busy: a take is starting or running.
  bool get isActive => status != VoiceRecordingStatus.idle;
}

/// One voice-note take at a time. Port of RN `hooks/useVoiceRecording.ts` and
/// the recording half of `ChatInput.tsx`, without the silence detection the
/// chat composer doesn't use.
///
/// A take ends four ways: [finish] (the stop button), the time limit, [cancel]
/// (the screen went away), or the notifier being disposed. The time limit
/// hands its take to the `onAutoStop` passed to [start].
final voiceRecordingProvider = NotifierProvider.autoDispose<VoiceRecording, VoiceRecordingState>(
  VoiceRecording.new,
);

class VoiceRecording extends Notifier<VoiceRecordingState> {
  VoiceRecorder? _recorder;
  StreamSubscription<double>? _levelSub;
  Timer? _limit;

  /// The running take's. From `clock`, not `Stopwatch()`, so tests can move
  /// time; made in [start] because it picks up the zone's clock when created.
  Stopwatch _clock = Stopwatch();
  final _levels = <double>[];
  void Function(VoiceTake take)? _onAutoStop;
  Duration _maxDuration = voiceNoteMaxDuration;

  /// Bumped by every start and end, so a start still waiting on the
  /// permission prompt doesn't begin a take nobody wants any more.
  int _generation = 0;

  @override
  VoiceRecordingState build() {
    ref.onDispose(() {
      _generation++;
      _stopTimers();
      final recorder = _recorder;
      if (recorder != null) {
        // Not awaited: dispose can't be. The take is dropped either way.
        recorder.cancel().whenComplete(recorder.dispose).ignore();
      }
    });
    return const VoiceRecordingState();
  }

  /// Starts a take. Returns false if the microphone is refused or a take is
  /// already going. [onAutoStop] gets the take if the time limit ends it.
  /// [maxDuration] defaults to the sports-room limit.
  Future<bool> start({
    required void Function(VoiceTake take) onAutoStop,
    Duration maxDuration = voiceNoteMaxDuration,
  }) async {
    if (state.isActive) return false;
    final generation = ++_generation;
    state = const VoiceRecordingState(status: VoiceRecordingStatus.starting);
    final recorder = _recorder ??= ref.read(voiceRecorderFactoryProvider)();
    try {
      final started = await recorder.start();
      if (generation != _generation || !ref.mounted) {
        if (started) await recorder.cancel();
        return false;
      }
      if (!started) {
        state = const VoiceRecordingState();
        return false;
      }
    } catch (e, st) {
      Log.error('[VoiceRecording] Couldn’t start', e, st);
      if (generation == _generation && ref.mounted) state = const VoiceRecordingState();
      return false;
    }

    _onAutoStop = onAutoStop;
    _maxDuration = maxDuration;
    _levels.clear();
    _clock = clock.stopwatch()..start();
    _levelSub = recorder.levels.listen(_levels.add);
    _limit = Timer.periodic(const Duration(milliseconds: 200), (_) => _tick());
    state = VoiceRecordingState(status: VoiceRecordingStatus.recording, remaining: _maxDuration);
    return true;
  }

  /// The stop button. Null if there is no take, or it couldn't be saved.
  Future<VoiceTake?> finish() async {
    if (!state.isRecording) return null;
    final held = _clock.elapsed;
    // Taken now: the wait below mustn't let the time limit end this take twice.
    _generation++;
    _stopTimers();
    if (held < voiceNoteMinDuration) {
      await Future<void>.delayed(voiceNoteMinDuration - held);
      // Cancelled, or the notifier went, while the recorder was held open.
      if (!ref.mounted || !state.isRecording) return null;
    }
    return _end();
  }

  /// Abandons the take, if any. Safe to call when idle.
  Future<void> cancel() async {
    if (!state.isActive) return;
    _generation++;
    _stopTimers();
    final recorder = _recorder;
    state = const VoiceRecordingState();
    try {
      await recorder?.cancel();
    } catch (e) {
      Log.warn('[VoiceRecording] Cancel failed: $e');
    }
  }

  void _tick() {
    if (!state.isRecording) return;
    final remaining = _maxDuration - _clock.elapsed;
    if (remaining <= Duration.zero) {
      _autoStop();
      return;
    }
    // The bar counts whole seconds, so don't rebuild on every tick.
    if (_seconds(remaining) != _seconds(state.remaining ?? Duration.zero)) {
      state = VoiceRecordingState(status: VoiceRecordingStatus.recording, remaining: remaining);
    }
  }

  static int _seconds(Duration d) => (d.inMilliseconds / 1000).ceil();

  Future<void> _autoStop() async {
    _generation++;
    _stopTimers();
    final take = await _end();
    if (take == null) return;
    final onAutoStop = _onAutoStop;
    if (onAutoStop == null || !ref.mounted) {
      take.discard();
      return;
    }
    onAutoStop(take);
  }

  /// Stops the recorder and builds the take from what was measured.
  Future<VoiceTake?> _end() async {
    final elapsed = _clock.elapsed;
    _clock.stop();
    final levels = [..._levels];
    state = const VoiceRecordingState();
    try {
      final path = await _recorder?.stop();
      if (path == null) return null;
      return VoiceTake(
        path: path,
        duration: voiceDurationSeconds(elapsed),
        waveform: buildWaveform(levels),
      );
    } catch (e, st) {
      Log.error('[VoiceRecording] Couldn’t save the take', e, st);
      return null;
    }
  }

  void _stopTimers() {
    _limit?.cancel();
    _limit = null;
    _levelSub?.cancel();
    _levelSub = null;
  }
}

/// RN `Math.max(1, Math.round(ms / 1000))`.
int voiceDurationSeconds(Duration elapsed) {
  final seconds = (elapsed.inMilliseconds / 1000).round();
  return seconds < 1 ? 1 : seconds;
}

/// RN `generateWaveform`: [levels] (dBFS) averaged into [bars] values from 0.1
/// to 1. With no samples, a flat 0.3.
///
/// Unlike RN, a take with fewer samples than bars spreads them across all the
/// bars. RN's fixed step left the trailing bars empty, and an empty bar
/// averaged to 0 dB, so a short take ended in a run of full-height bars.
List<double> buildWaveform(List<double> levels, {int bars = 20}) {
  if (levels.isEmpty) return List.filled(bars, 0.3);
  return List.generate(bars, (i) {
    final start = i * levels.length ~/ bars;
    final end = ((i + 1) * levels.length ~/ bars).clamp(start + 1, levels.length);
    final chunk = levels.sublist(start, end);
    final average = chunk.reduce((a, b) => a + b) / chunk.length;
    // -60 dB (quiet room) to -10 dB (loud) maps onto the bar height.
    return ((average + 60) / 50).clamp(0.1, 1.0);
  });
}
