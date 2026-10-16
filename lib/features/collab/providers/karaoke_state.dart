import '../data/lyrics_models.dart';
import '../data/studio_events.dart';
import '../data/studio_repository.dart';

/// What a room needs to open the karaoke screen. RN `lyrics-recording`'s route
/// params.
class KaraokeArgs {
  const KaraokeArgs({this.studioId, this.songId, this.keyPassword, this.queueSongIds = const []});

  /// The room. Null is solo practice: no one else, nothing sent to a server.
  final String? studioId;

  /// Set when this device picked the song, which makes it the host. A joiner
  /// has none and is told the room's song once in.
  final String? songId;
  final String? keyPassword;

  /// Songs to queue behind [songId], once the room has been joined.
  final List<String> queueSongIds;

  bool get hasStudio => studioId != null && studioId!.isNotEmpty;

  /// Arrived having picked the song: the room's host (RN `songId` truthiness).
  bool get startedHere => songId != null && songId!.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is KaraokeArgs &&
      other.studioId == studioId &&
      other.songId == songId &&
      other.keyPassword == keyPassword &&
      other.queueSongIds.join(',') == queueSongIds.join(',');

  @override
  int get hashCode => Object.hash(studioId, songId, keyPassword, queueSongIds.join(','));
}

/// A recorded take on this device. RN `Recording`.
class Take {
  const Take({
    required this.id,
    required this.path,
    required this.seconds,
    required this.timestampMs,
    this.uploaded = false,
    this.fileId,
  });

  final String id;
  final String path;
  final int seconds;
  final int timestampMs;
  final bool uploaded;

  /// The server's id for the take once it's acked; what `delete_take` needs.
  final String? fileId;

  Take copyWith({bool? uploaded, String? fileId}) => Take(
    id: id,
    path: path,
    seconds: seconds,
    timestampMs: timestampMs,
    uploaded: uploaded ?? this.uploaded,
    fileId: fileId ?? this.fileId,
  );
}

/// RN `CollectionPhase`, less the unused `saving`.
enum UploadPhase { idle, uploading, complete, error }

/// What the host can do with the controls row. RN `ControlsMode`.
enum ControlsMode { idle, countdown, recording, takeReady }

const _keep = Object();

class KaraokeState {
  const KaraokeState({
    required this.role,
    this.isLoading = true,
    this.error,
    this.song,
    this.lyrics = const [],
    this.connected = false,
    this.hasConnected = false,
    this.participants = const [],
    this.queue = const [],
    this.singerRequests = const [],
    this.hasRequestedSinger = false,
    this.isCountingDown = false,
    this.countdownSeconds = 3,
    this.isRecording = false,
    this.recordingSeconds = 0,
    this.isLoaded = false,
    this.isPlaying = false,
    this.duration = Duration.zero,
    this.takes = const [],
    this.activeTakeId,
    this.isPreviewing = false,
    this.isSaving = false,
    this.uploadPhase = UploadPhase.idle,
    this.uploadMessage = '',
    this.performers = const [],
    this.hostName,
    this.studioRecording = false,
  });

  final StudioRole role;

  /// The song is loading (or not yet known, for a joiner).
  final bool isLoading;
  final String? error;
  final KaraokeSong? song;
  final List<LyricLine> lyrics;

  /// The socket is up. Only meaningful inside a room.
  final bool connected;

  /// It has been up at least once, so a drop reads "Reconnecting".
  final bool hasConnected;
  final List<RoomParticipant> participants;
  final List<QueueItem> queue;

  /// Host only.
  final List<SingerRequest> singerRequests;
  final bool hasRequestedSinger;
  final bool isCountingDown;
  final int countdownSeconds;
  final bool isRecording;
  final int recordingSeconds;

  /// The backing track is ready to play.
  final bool isLoaded;
  final bool isPlaying;
  final Duration duration;
  final List<Take> takes;

  /// The take (or merged preview) being played back.
  final String? activeTakeId;

  /// A merged preview is being fetched.
  final bool isPreviewing;
  final bool isSaving;
  final UploadPhase uploadPhase;
  final String uploadMessage;

  /// Who sings the current take, for listeners.
  final List<String> performers;
  final String? hostName;

  /// The room says a take is under way (RN `studioState === 'RECORDING'`).
  final bool studioRecording;

  bool get isPerformer => role != StudioRole.listener;

  /// A take or its countdown is running: nothing else may change.
  bool get lockedForTake => isRecording || isCountingDown;

  ControlsMode get mode => isCountingDown
      ? ControlsMode.countdown
      : isRecording
      ? ControlsMode.recording
      : role == StudioRole.producer && takes.isNotEmpty
      ? ControlsMode.takeReady
      : ControlsMode.idle;

  KaraokeState copyWith({
    StudioRole? role,
    bool? isLoading,
    Object? error = _keep,
    Object? song = _keep,
    List<LyricLine>? lyrics,
    bool? connected,
    bool? hasConnected,
    List<RoomParticipant>? participants,
    List<QueueItem>? queue,
    List<SingerRequest>? singerRequests,
    bool? hasRequestedSinger,
    bool? isCountingDown,
    int? countdownSeconds,
    bool? isRecording,
    int? recordingSeconds,
    bool? isLoaded,
    bool? isPlaying,
    Duration? duration,
    List<Take>? takes,
    Object? activeTakeId = _keep,
    bool? isPreviewing,
    bool? isSaving,
    UploadPhase? uploadPhase,
    String? uploadMessage,
    List<String>? performers,
    Object? hostName = _keep,
    bool? studioRecording,
  }) => KaraokeState(
    role: role ?? this.role,
    isLoading: isLoading ?? this.isLoading,
    error: identical(error, _keep) ? this.error : error as String?,
    song: identical(song, _keep) ? this.song : song as KaraokeSong?,
    lyrics: lyrics ?? this.lyrics,
    connected: connected ?? this.connected,
    hasConnected: hasConnected ?? this.hasConnected,
    participants: participants ?? this.participants,
    queue: queue ?? this.queue,
    singerRequests: singerRequests ?? this.singerRequests,
    hasRequestedSinger: hasRequestedSinger ?? this.hasRequestedSinger,
    isCountingDown: isCountingDown ?? this.isCountingDown,
    countdownSeconds: countdownSeconds ?? this.countdownSeconds,
    isRecording: isRecording ?? this.isRecording,
    recordingSeconds: recordingSeconds ?? this.recordingSeconds,
    isLoaded: isLoaded ?? this.isLoaded,
    isPlaying: isPlaying ?? this.isPlaying,
    duration: duration ?? this.duration,
    takes: takes ?? this.takes,
    activeTakeId: identical(activeTakeId, _keep) ? this.activeTakeId : activeTakeId as String?,
    isPreviewing: isPreviewing ?? this.isPreviewing,
    isSaving: isSaving ?? this.isSaving,
    uploadPhase: uploadPhase ?? this.uploadPhase,
    uploadMessage: uploadMessage ?? this.uploadMessage,
    performers: performers ?? this.performers,
    hostName: identical(hostName, _keep) ? this.hostName : hostName as String?,
    studioRecording: studioRecording ?? this.studioRecording,
  );
}

enum NoticeTone { info, success, error }

/// Something for the screen to tell the user or ask them. The controller can't
/// show dialogs, so it sends these and the screen does. RN's `showError` /
/// `showSuccess` / `showBanner` / `showConfirm`.
sealed class KaraokeEvent {
  const KaraokeEvent();
}

/// A toast, with an optional bold [title].
class KaraokeNotice extends KaraokeEvent {
  const KaraokeNotice(this.message, {this.title, this.tone = NoticeTone.error});

  final String? title;
  final String message;
  final NoticeTone tone;
}

enum PromptAction {
  /// Leave the screen.
  leave,

  /// Go to the Collab tab.
  home,

  /// Accept being made a singer.
  becomeSinger,
}

/// A question the user answers with [confirmText] (doing [action]) or
/// [cancelText] (nothing). RN `showConfirm`.
class KaraokePrompt extends KaraokeEvent {
  const KaraokePrompt({
    required this.title,
    required this.message,
    required this.confirmText,
    required this.cancelText,
    required this.action,
  });

  final String title;
  final String message;
  final String confirmText;
  final String cancelText;
  final PromptAction action;
}

/// The server rejected the room's key.
class InvalidKeyEvent extends KaraokeEvent {
  const InvalidKeyEvent();
}

/// The room was closed under us. Everything has stopped; the screen explains
/// and leaves.
class StudioClosedEvent extends KaraokeEvent {
  const StudioClosedEvent(this.message);

  final String message;
}

/// Said aloud by a screen reader, never shown.
class AnnounceEvent extends KaraokeEvent {
  const AnnounceEvent(this.message);

  final String message;
}
