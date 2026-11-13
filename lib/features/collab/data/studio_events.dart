import '../../../core/api/avatar_url.dart';
import '../../../core/api/json.dart';
import 'studio_repository.dart';

/// The studio socket's event names. RN `services/socket/music-studio.socket.ts`
/// and `MusicStudioEvents` in `types/music-studio.types.ts`; the server side is
/// chumme-api's studio handlers.
abstract final class StudioEvents {
  // Emitted
  static const joinStudio = 'join_studio';
  static const leaveStudio = 'leave_studio';
  static const closeStudio = 'close_studio';
  static const requestSinger = 'request_singer';
  static const approveSinger = 'approve_singer';

  /// The server's name for a denial is `reject_singer`.
  static const denySinger = 'reject_singer';
  static const cancelSingerRequest = 'cancel_singer_request';
  static const recordingCountdown = 'recording_countdown';
  static const cancelCountdown = 'cancel_countdown';
  static const discardTakes = 'discard_takes';
  static const deleteTake = 'delete_take';
  static const seekTrack = 'seek_track';
  static const selectSong = 'select_song';
  static const queueSong = 'queue_song';
  static const removeQueuedSong = 'remove_queued_song';
  static const playNextSong = 'play_next_song';
  static const syncLyrics = 'sync_lyrics';
  static const audioChunk = 'audio_chunk';

  // Received
  static const connect = 'connect';
  static const disconnect = 'disconnect';
  static const joinStudioSuccess = 'join_studio_success';
  static const studioClosed = 'studio_closed';
  static const studioPresenceUpdate = 'studio_presence_update';
  static const singerRequest = 'singer_request';
  static const singerApproved = 'singer_approved';
  static const singerRejected = 'singer_rejected';
  static const singerRequestCancelled = 'singer_request_cancelled';
  static const countdownStarted = 'countdown_started';
  static const countdownCancelled = 'countdown_cancelled';
  static const takesDiscarded = 'takes_discarded';
  static const takeDeleted = 'take_deleted';
  static const trackSeeked = 'track_seeked';
  static const recordingStarted = 'recording_started';
  static const recordingStopped = 'recording_stopped';
  static const recordingSaved = 'recording_saved';
  static const songChanged = 'song_changed';
  static const queueUpdated = 'queue_updated';
  static const lyricProgress = 'lyric_progress';

  /// Every failure the screen listens for. The server sends `<action>_failed`,
  /// and some failures (`REQUEST_NOT_PENDING`) as a bare `error`.
  static const errors = [
    'create_studio_failed',
    'join_studio_failed',
    'leave_studio_failed',
    'close_studio_failed',
    'update_role_failed',
    'request_singer_failed',
    'approve_singer_failed',
    'reject_singer_failed',
    'recording_countdown_failed',
    'start_recording_failed',
    'stop_recording_failed',
    'save_recording_failed',
    'select_song_failed',
    'get_karaoke_list_failed',
    'queue_song_failed',
    'queue_action_failed',
    'pass_microphone_failed',
    'vocal_role_failed',
    'make_all_singers_failed',
    'set_max_members_failed',
    'cancel_singer_request_failed',
    'cancel_countdown_failed',
    'discard_takes_failed',
    'delete_take_failed',
    'seek_track_failed',
    'error',
  ];
}

/// How the server spells a [StudioRole].
extension StudioRoleWire on StudioRole {
  String get wire => switch (this) {
    StudioRole.listener => 'LISTENER',
    StudioRole.singer => 'SINGER',
    StudioRole.producer => 'PRODUCER',
  };

  /// Singers and the host record; listeners only hear.
  bool get canRecord => this != StudioRole.listener;
}

/// A member in `join_studio_success.users`. RN `StudioUser`.
class StudioUser {
  const StudioUser({
    required this.userId,
    required this.name,
    required this.role,
    this.isConnected = false,
  });

  final String userId;
  final String name;
  final StudioRole role;
  final bool isConnected;

  static StudioUser? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final id = _text(raw['userId']);
    if (id == null) return null;
    return StudioUser(
      userId: id,
      name: _text(raw['name']) ?? 'User',
      role: StudioRole.parse(raw['role']),
      isConnected: raw['isConnected'] == true,
    );
  }
}

/// A song waiting its turn. RN `QueueItem`.
class QueueItem {
  const QueueItem({
    required this.musicId,
    required this.title,
    required this.artist,
    required this.queuedByName,
    this.cover,
  });

  final String musicId;
  final String title;
  final String artist;
  final String? cover;
  final String queuedByName;

  static QueueItem? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final id = _text(raw['musicId']);
    if (id == null) return null;
    return QueueItem(
      musicId: id,
      title: _text(raw['title']) ?? 'Unknown',
      artist: _text(raw['artist']) ?? '',
      cover: _text(raw['cover']),
      queuedByName: _text(raw['queuedByName']) ?? 'Someone',
    );
  }

  static List<QueueItem> listFrom(Object? raw) =>
      raw is List ? raw.map(fromJson).nonNulls.toList() : const [];
}

/// A listener asking to sing, as the host sees it.
class SingerRequest {
  const SingerRequest({required this.userId, required this.userName});

  final String userId;
  final String userName;
}

/// Someone in the room. RN `SessionParticipant`, which only ever has a
/// name: presence carries no avatar.
class RoomParticipant {
  const RoomParticipant({
    required this.userId,
    required this.name,
    this.avatarUrl,
    this.isRecording = false,
  });

  final String userId;
  final String name;
  final String? avatarUrl;
  final bool isRecording;

  /// `studio_presence_update.allUsers`.
  static List<RoomParticipant> listFromPresence(Object? payload) {
    final all = payload is Map ? payload['allUsers'] : null;
    if (all is! List) return const [];
    return [
      for (final u in all.whereType<Map<String, dynamic>>())
        if (_text(u['userId']) case final id?)
          RoomParticipant(
            userId: id,
            name: _text(u['name']) ?? 'User',
            avatarUrl: avatarUrlFrom(u),
          ),
    ];
  }
}

String? _text(Object? v) => v is String && v.isNotEmpty ? v : (v is num ? v.toString() : null);

/// Reads a socket payload as a JSON object, or an empty one.
Json asJson(Object? data) => data is Map<String, dynamic> ? data : const <String, dynamic>{};

/// A string field of a socket payload.
String? textField(Json json, String key) => _text(json[key]);
