import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/logging/logger.dart';
import '../data/music_models.dart';

/// Reads an audio file's length. Lets tests run without the platform player.
abstract interface class DurationProbe {
  /// The length of [url] in seconds. Null when it can't be read.
  Future<double?> probe(String url);
}

/// Loads the file into a player that never plays. RN `probeAudioDuration`.
class JustAudioDurationProbe implements DurationProbe {
  /// Each probe holds a native player, so a long list loads a few at a time.
  static const maxConcurrent = 3;

  /// Gives up on a file that never reports a length (bad URL, unsupported codec).
  static const timeout = Duration(seconds: 15);

  int _active = 0;
  final _waiting = Queue<Completer<void>>();

  @override
  Future<double?> probe(String url) async {
    await _acquire();
    // Never plays, so it leaves the audio session and interruptions to the
    // music player.
    final player = AudioPlayer(handleInterruptions: false, handleAudioSessionActivation: false);
    try {
      final d = await player.setUrl(url).timeout(timeout);
      return d == null || d <= Duration.zero ? null : d.inMilliseconds / 1000;
    } on Object catch (e) {
      Log.warn('[SongDuration] Could not read the length of $url: $e');
      return null;
    } finally {
      unawaited(player.dispose());
      _release();
    }
  }

  Future<void> _acquire() async {
    if (_active < maxConcurrent) {
      _active++;
      return;
    }
    final turn = Completer<void>();
    _waiting.add(turn);
    await turn.future;
  }

  /// Hands the slot to the next probe in line, if any.
  void _release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeFirst().complete();
    } else {
      _active--;
    }
  }
}

final durationProbeProvider = Provider<DurationProbe>((ref) => JustAudioDurationProbe());

/// The length read from an audio file. Kept for the session, so each file is
/// probed once, as in RN `useSongDurations`; null when it can't be read.
final probedDurationProvider = FutureProvider.family<double?, String>(
  (ref, fileUrl) => ref.watch(durationProbeProvider).probe(fileUrl),
);

/// [track]'s length: the server's, else the one read from its file. Null
/// while that's being read, or when neither is known.
double? trackSeconds(WidgetRef ref, Track track) {
  if (track.durationSeconds != null) return track.durationSeconds;
  final url = track.fileUrl;
  return url == null ? null : ref.watch(probedDurationProvider(url)).value;
}
