import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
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

part 'karaoke/playback.dart';
part 'karaoke/recording.dart';
part 'karaoke/room_events.dart';
part 'karaoke/takes.dart';
part 'karaoke/uploads.dart';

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
///
/// The class is split across `karaoke/` by concern, one mixin per file.
class KaraokeController extends _KaraokeBase
    with _Playback, _Uploads, _Microphone, _Takes, _Recording, _RoomEvents {
  KaraokeController(super.args);

  final List<StreamSubscription<Object?>> _subs = [];
  bool _left = false;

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
}

/// What every part of [KaraokeController] shares: the room, the engines, and
/// the notifiers the screen listens to.
abstract class _KaraokeBase extends Notifier<KaraokeState> {
  _KaraokeBase(this.args);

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

  String? _resolvedSongId;

  /// The id a take is filed under, and looked up by on Save: always the same
  /// value. `resolvedSongId` arrives asynchronously for a joiner, so a take
  /// recorded before it lands falls back to the loaded song's id, as RN does.
  String? get effectiveSongId => _resolvedSongId ?? state.song?.id;

  bool _stopping = false;
  int _recordingStartedAtMs = 0;

  String get _userId => ref.read(currentUserProvider)?.id ?? '';

  AudioEngine get _backing => ref.read(backingEngineProvider);
  AudioEngine get _preview => ref.read(previewEngineProvider);

  void _emit(String event, Object? data) => _socket?.emit(event, data);

  void _emitEvent(KaraokeEvent event) {
    if (!_events.isClosed) _events.add(event);
  }
}
