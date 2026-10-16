import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/avatar_url.dart';
import '../../../core/api/json.dart';
import '../../community/data/community_socket.dart';

/// A member's part in a studio (room). RN `StudioRole`.
enum StudioRole {
  listener,
  singer,

  /// The host. RN's lobby calls this `admin`.
  producer;

  static StudioRole parse(Object? raw) => switch (raw is String ? raw.toLowerCase() : '') {
    'producer' || 'admin' => producer,
    'singer' => singer,
    _ => listener,
  };
}

class StudioMember {
  const StudioMember({required this.id, required this.name, required this.role, this.avatarUrl});

  final String id;
  final String name;
  final StudioRole role;
  final String? avatarUrl;

  /// Older payloads carried the profile on the row itself, under other names,
  /// so the name falls back through all of them (RN `room-overview.tsx`).
  factory StudioMember.fromJson(Json json) {
    final user = json['user'] is Map<String, dynamic>
        ? json['user'] as Json
        : const <String, dynamic>{};
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
    final email = text(user['email']);

    return StudioMember(
      id: text(json['userId']) ?? text(user['id']) ?? text(json['id']) ?? '',
      name:
          text(user['username']) ??
          text(user['name']) ??
          text(json['name']) ??
          text(json['username']) ??
          text(user['displayName']) ??
          text(json['displayName']) ??
          text(user['fullName']) ??
          text(json['fullName']) ??
          email?.split('@').first ??
          'User',
      role: StudioRole.parse(json['role']),
      avatarUrl: avatarUrlFrom(user) ?? avatarUrlFrom(json),
    );
  }
}

/// A room as the Room Browser lists it. RN `MusicStudio`.
class Studio {
  const Studio({
    required this.id,
    required this.name,
    required this.ownerId,
    this.ownerName,
    this.keyPassword,
    this.activeSongId,
    this.studioType,
    this.activeMembers = 0,
    this.totalMembers = 0,
    this.deleted = false,
  });

  final String id;
  final String name;
  final String ownerId;
  final String? ownerName;

  /// The invite code. Only private rooms have one, and RN tells private from
  /// public by it.
  final String? keyPassword;

  /// Set once the host has picked a song.
  final String? activeSongId;
  final String? studioType;
  final int activeMembers;
  final int totalMembers;
  final bool deleted;

  bool get isPrivate => keyPassword != null && keyPassword!.isNotEmpty;
  bool get hasSong => activeSongId != null && activeSongId!.isNotEmpty;

  factory Studio.fromJson(Json json) {
    String? text(Object? v) => v is String && v.isNotEmpty ? v : null;
    final owner = json['owner'] is Map<String, dynamic> ? json['owner'] as Json : null;
    final raw = json['members'];
    final members = raw is List ? raw.whereType<Map<String, dynamic>>().toList() : <Json>[];

    return Studio(
      id: text(json['id']) ?? '',
      name: text(json['name']) ?? '',
      ownerId: text(json['ownerId']) ?? '',
      ownerName: text(owner?['name']),
      keyPassword: text(json['keyPassword']),
      activeSongId: text(json['activeSongId']),
      studioType: text(json['studioType']),
      activeMembers: members.where((m) => m['isActive'] == true).length,
      totalMembers: members.length,
      deleted: json['deletedAt'] != null,
    );
  }
}

/// What `save-recording` answers with. RN `AsyncJobResponse`.
class SaveJob {
  const SaveJob({this.chunkCount});

  /// How many takes the server holds. Null when an older server leaves it out.
  final int? chunkCount;

  factory SaveJob.fromJson(Object? body) {
    final data = unwrapData(body);
    final count = data is Map ? data['chunkCount'] : null;
    return SaveJob(chunkCount: count is num ? count.toInt() : null);
  }
}

final studioRepositoryProvider = Provider((ref) => StudioRepository(ref.watch(dioProvider)));

/// Music-studio REST calls. RN `services/api/music-studio.service.ts`. Only
/// what the room browser, overview and lobby use.
class StudioRepository {
  StudioRepository(this._dio);

  final Dio _dio;

  /// `GET /api/v1/music-studios/list`: the open Crowdsinging rooms. RN asks for
  /// the first 20 and never pages.
  Future<List<Studio>> studios() async {
    final res = await guardApi(
      () => _dio.get<Object?>(
        '/api/v1/music-studios/list',
        queryParameters: {'studioType': 'CROWDSINGING', 'page': 1, 'limit': 20},
      ),
    );
    return unwrapList(res.data).map(Studio.fromJson).where((s) => s.id.isNotEmpty).toList();
  }

  /// `POST /api/v1/music-studios/create`. A [keyPassword] makes the room
  /// private.
  Future<Studio> create({required String name, String? keyPassword}) async {
    final res = await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/music-studios/create',
        data: {'name': name, 'studioType': 'CROWDSINGING', 'keyPassword': ?keyPassword},
      ),
    );
    return Studio.fromJson(unwrapObject(res.data));
  }

  /// `GET /api/v1/music-studios/:id/users`.
  Future<List<StudioMember>> members(String studioId) async {
    final res = await guardApi(() => _dio.get<Object?>('/api/v1/music-studios/$studioId/users'));
    return unwrapList(res.data).map(StudioMember.fromJson).where((m) => m.id.isNotEmpty).toList();
  }

  /// `POST /api/v1/music-studios/:id/join`. A private room needs its
  /// [keyPassword]. Returns the room.
  Future<Studio> join(String studioId, {String? keyPassword}) async {
    final res = await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/music-studios/$studioId/join',
        data: {'keyPassword': ?keyPassword},
      ),
    );
    return Studio.fromJson(unwrapObject(res.data));
  }

  /// `POST /api/v1/music-studios/:id/start-recording`: tells everyone in the
  /// room (over the socket) a take has begun.
  Future<void> startRecording(String studioId, {String? musicId}) async {
    await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/music-studios/$studioId/start-recording',
        data: {'clientTimestamp': DateTime.now().millisecondsSinceEpoch, 'musicId': ?musicId},
      ),
    );
  }

  /// `POST /api/v1/music-studios/:id/stop-recording`.
  Future<void> stopRecording(String studioId) async {
    await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/music-studios/$studioId/stop-recording',
        data: {'clientTimestamp': DateTime.now().millisecondsSinceEpoch},
      ),
    );
  }

  /// `POST /api/v1/music-studios/:id/save-recording`: the server merges every
  /// take on file for [musicId] into one recording. It answers at once with the
  /// number of takes it holds ([SaveJob.chunkCount]); the merged recording
  /// arrives later as `recording_saved` on the socket.
  Future<SaveJob> saveRecording(String studioId, String musicId, {int? duration}) async {
    final res = await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/music-studios/$studioId/save-recording',
        data: {'musicId': musicId, 'duration': ?duration},
      ),
    );
    return SaveJob.fromJson(res.data);
  }

  /// `POST /api/v1/music-studios/:id/preview-recording`: a throwaway merge of
  /// the takes so far. Returns its URL, or null if the server didn't send one
  /// (it normally comes later as `preview_ready`).
  Future<String?> previewRecording(String studioId, String musicId) async {
    final res = await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/music-studios/$studioId/preview-recording',
        data: {'musicId': musicId},
      ),
    );
    final data = unwrapData(res.data);
    final url = data is Map ? data['previewUrl'] : null;
    return url is String && url.isNotEmpty ? url : null;
  }

  /// `POST /api/v1/music-studios/:id/leave`.
  Future<void> leave(String studioId) async {
    await guardApi(() => _dio.post<Object?>('/api/v1/music-studios/$studioId/leave'));
  }

  /// `DELETE /api/v1/music-studios/:id`: closes the room for everyone. Owner
  /// only.
  Future<void> close(String studioId) async {
    await guardApi(() => _dio.delete<Object?>('/api/v1/music-studios/$studioId'));
  }
}

final studioSocketProvider = Provider((ref) => StudioSocket(ref.watch(ensureRoomSocketProvider)));

/// The studio events the room screens emit, on the shared socket. RN
/// `services/socket/music-studio.socket.ts`.
class StudioSocket {
  StudioSocket(this._ensure);

  final Future<RoomSocket> Function() _ensure;

  /// Tells the room which song is active.
  Future<void> selectSong({required String studioId, required String musicId}) =>
      _emit('select_song', {'studioId': studioId, 'musicId': musicId});

  /// Calls [handler] whenever any room closes, so the Room Browser can drop it.
  /// Returns the way to stop listening.
  Future<void Function()> onClosed(void Function() handler) async {
    final socket = await _ensure();
    void listener(dynamic _) => handler();
    socket.on('studio_closed', listener);
    return () => socket.off('studio_closed', listener);
  }

  Future<void> leave(String studioId) => _emit('leave_studio', {'studioId': studioId});

  /// Owner leaving: closes the studio for everyone.
  Future<void> close(String studioId) => _emit('close_studio', {'studioId': studioId});

  Future<void> _emit(String event, Object data) async => (await _ensure()).emit(event, data);
}
