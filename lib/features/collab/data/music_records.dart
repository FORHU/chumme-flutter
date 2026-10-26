import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/api/json.dart';
import '../../../core/auth/auth_session.dart';
import 'music_models.dart';

/// A saved recording: the merged take of a song. RN `MusicRecord` as
/// `mapBackendRecord` in `hooks/api/useMusicRecords.ts` leaves it.
class MusicRecording {
  const MusicRecording({
    required this.id,
    required this.title,
    required this.artist,
    this.musicId,
    this.coverUrl,
    this.audioUrl,
    this.durationSeconds,
    this.createdAt,
  });

  final String id;
  final String? musicId;
  final String title;
  final String artist;
  final String? coverUrl;

  /// Where the take plays from, or null when the record has no file.
  final String? audioUrl;
  final double? durationSeconds;
  final DateTime? createdAt;

  static MusicRecording? fromJson(Json json) {
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;

    final music = json['music'] is Map<String, dynamic> ? json['music'] as Json : null;
    final track = music == null ? null : Track.fromJson(music);
    final file = json['file'] is Map<String, dynamic> ? json['file'] as Json : null;

    // RN `getRecordingUrl`: the File relation, else a direct URL; stored URLs
    // can lack a scheme.
    final rawUrl = [
      file?['fileUrl'],
      json['recordingUrl'],
    ].whereType<String>().where((s) => s.trim().isNotEmpty).firstOrNull;

    final seconds = [
      json['recordDuration'],
      json['duration'],
    ].whereType<num>().where((n) => n > 0).firstOrNull;

    return MusicRecording(
      id: id,
      musicId: json['musicId'] is String ? json['musicId'] as String : track?.id,
      title: track?.title ?? 'Unknown Song',
      artist: track?.artistName ?? 'Unknown Artist',
      coverUrl: track?.coverUrl,
      audioUrl: rawUrl == null ? null : _withScheme(rawUrl.trim()),
      durationSeconds: seconds?.toDouble(),
      createdAt: DateTime.tryParse(json['createdAt'] is String ? json['createdAt'] as String : ''),
    );
  }

  /// RN `ensureHttps`, which lets `file://` through too.
  static String _withScheme(String url) =>
      url.startsWith('http://') || url.startsWith('https://') || url.startsWith('file://')
      ? url
      : 'https://$url';
}

final musicRecordsRepositoryProvider = Provider(
  (ref) => MusicRecordsRepository(ref.watch(dioProvider)),
);

/// Saved recordings. RN `services/api/music-records.service.ts`.
class MusicRecordsRepository {
  MusicRecordsRepository(this._dio);

  final Dio _dio;

  /// `GET /api/v1/music-records/album/:userId`, newest first. RN
  /// `fetchMyRecords`, which asks for 50.
  Future<List<MusicRecording>> myRecordings(String userId, {int limit = 50}) async {
    final res = await guardApi(
      () => _dio.get<Object?>(
        '/api/v1/music-records/album/$userId',
        queryParameters: {'limit': limit},
      ),
    );
    final records = unwrapList(res.data).map(MusicRecording.fromJson).nonNulls.toList();
    // Undated records sort last.
    records.sort(
      (a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
        a.createdAt?.millisecondsSinceEpoch ?? 0,
      ),
    );
    return records;
  }

  /// `DELETE /api/v1/music-records/:id`.
  Future<void> delete(String id) async {
    await guardApi(() => _dio.delete<Object?>('/api/v1/music-records/$id'));
  }
}

final myRecordingsProvider = AsyncNotifierProvider.autoDispose<MyRecordings, List<MusicRecording>>(
  MyRecordings.new,
);

/// The signed-in user's recordings. RN `useMusicRecords` as My Recordings
/// uses it.
class MyRecordings extends AsyncNotifier<List<MusicRecording>> {
  @override
  Future<List<MusicRecording>> build() async {
    final userId = ref.watch(currentUserProvider.select((u) => u?.id));
    if (userId == null || userId.isEmpty) return const [];
    return ref.read(musicRecordsRepositoryProvider).myRecordings(userId);
  }

  /// Reloads, keeping the list on screen meanwhile. A failure shows over
  /// the list rather than replacing it.
  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Object {
      // Shown from [state].
    }
  }

  /// Deletes on the server, then drops the row. Throws [ApiException] if the
  /// server refused, leaving the list as it was.
  Future<void> delete(String id) async {
    await ref.read(musicRecordsRepositoryProvider).delete(id);
    final current = state.value;
    if (current != null && ref.mounted) {
      state = AsyncData([...current.where((r) => r.id != id)]);
    }
  }

  /// Deletes still waiting out their delay, by recording id.
  final _pending = <String, ({Timer timer, MusicRecording recording, int index})>{};
  bool _flushOnDispose = false;

  /// Takes [recording] off the list now and deletes it on the server [after]
  /// that long (the Undo window), unless [undoDelete] comes first. [onFailed]
  /// hears a refused delete, after the row has come back.
  ///
  /// Leaving the screen disposes this; a delete still waiting is sent then.
  void deleteLater(
    MusicRecording recording, {
    required Duration after,
    required void Function(Object error) onFailed,
  }) {
    final current = state.value;
    if (current == null) return;
    final index = current.indexWhere((r) => r.id == recording.id);
    if (index == -1) return;
    final repo = ref.read(musicRecordsRepositoryProvider);
    if (!_flushOnDispose) {
      _flushOnDispose = true;
      ref.onDispose(() {
        for (final MapEntry(:key, value: (:timer, recording: _, index: _)) in _pending.entries) {
          timer.cancel();
          repo.delete(key).ignore();
        }
        _pending.clear();
      });
    }
    state = AsyncData([...current]..removeAt(index));
    _pending[recording.id] = (
      recording: recording,
      index: index,
      timer: Timer(after, () async {
        _pending.remove(recording.id);
        try {
          await repo.delete(recording.id);
        } on Object catch (e) {
          if (!ref.mounted) return;
          _putBack(recording, index);
          onFailed(e);
        }
      }),
    );
  }

  /// Brings back a recording [deleteLater] took off, before it was sent.
  void undoDelete(String id) {
    final pending = _pending.remove(id);
    if (pending == null) return;
    pending.timer.cancel();
    _putBack(pending.recording, pending.index);
  }

  void _putBack(MusicRecording recording, int index) {
    final current = [...?state.value];
    if (current.any((r) => r.id == recording.id)) return;
    current.insert(index.clamp(0, current.length), recording);
    state = AsyncData(current);
  }
}
