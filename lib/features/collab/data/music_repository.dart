import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/api/json.dart';
import 'lyrics_models.dart';
import 'music_models.dart';

final musicRepositoryProvider = Provider((ref) => MusicRepository(ref.watch(dioProvider)));

/// Songs, playlists and likes. RN `services/api/music.service.ts`,
/// `playlist.service.ts`, `music-player.service.ts` and `artist.service.ts`.
///
/// RN swallows failures on most of these and hands back `[]` or `null`, which
/// shows a broken request as an empty library. Here they throw
/// [ApiException]s, so a screen can say what went wrong and offer a retry.
class MusicRepository {
  MusicRepository(this._dio);

  final Dio _dio;

  /// `GET /api/v1/music/list`. Karaoke tracks are included unless
  /// [allowKaraoke] is off. RN filters `isKaraoke` client-side too: the
  /// server-side filter times out.
  Future<List<Track>> musics({
    int? page,
    int? limit,
    String? search,
    String? playlistId,
    bool allowKaraoke = true,
  }) async {
    final res = await guardApi(
      () => _dio.get<Object?>(
        '/api/v1/music/list',
        queryParameters: {
          'page': ?page,
          'limit': ?limit,
          if (search != null && search.isNotEmpty) 'search': search,
          'playlistId': ?playlistId,
        },
      ),
    );
    return _tracks(unwrapList(res.data), allowKaraoke: allowKaraoke);
  }

  /// Every song in the catalogue: `GET /api/v1/music/list` page by page until
  /// `meta.totalPages`. RN stops at the first 100.
  ///
  /// [maxPages] guards against a server that ignores `page` and answers every
  /// request with the same full page.
  Future<List<Track>> allMusics({
    bool allowKaraoke = true,
    int pageSize = 100,
    int maxPages = 50,
  }) async {
    final tracks = <Track>[];
    for (var page = 1; page <= maxPages; page++) {
      final res = await guardApi(
        () => _dio.get<Object?>(
          '/api/v1/music/list',
          queryParameters: {'page': page, 'limit': pageSize},
        ),
      );
      final items = unwrapList(res.data);
      tracks.addAll(_tracks(items, allowKaraoke: allowKaraoke));

      final body = res.data;
      final meta = body is Map ? body['meta'] : null;
      final totalPages = meta is Map ? meta['totalPages'] : null;
      if (items.length < pageSize || (totalPages is num && page >= totalPages)) break;
    }
    // Pages can shift while we read them; keep each song once.
    final seen = <String>{};
    return [
      for (final t in tracks)
        if (seen.add(t.id)) t,
    ];
  }

  /// `GET /api/v1/music/:id`, read for the karaoke screen: the audio file and
  /// the lyrics. RN `getMusicById`, which hands back null for a song it can't
  /// load; this throws [KaraokeLoadException] with the reason instead, for the
  /// screen's error view.
  Future<KaraokeSong> karaokeSong(String id) async {
    final Object? body;
    try {
      body = (await guardApi(() => _dio.get<Object?>('/api/v1/music/$id'))).data;
    } on ApiException catch (e) {
      throw KaraokeLoadException(e.message);
    }
    final data = unwrapData(body);
    if (data is! Map<String, dynamic> || !isMusicRecord(data)) {
      throw const KaraokeLoadException('Song not found');
    }
    return parseKaraokeSong(data);
  }

  /// `POST /api/v1/music/create`: registers an uploaded audio file as a song.
  /// [musicFileId] is what `FileUploadRepository.uploadMusic` handed back.
  /// [lyrics] are stored as the transcription the karaoke screen scrolls. RN
  /// `uploadMusicWithLyrics`.
  Future<Track> createMusic({
    required String musicFileId,
    required String title,
    String? lyrics,
    double? durationSeconds,
  }) async {
    final text = lyrics?.trim() ?? '';
    final res = await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/music/create',
        data: {
          'musicFileId': musicFileId,
          'title': title,
          'release_date': DateTime.now().toUtc().toIso8601String(),
          'meta_data': {
            if (text.isNotEmpty) 'transcription': {'text': text},
          },
          if (text.isNotEmpty) 'hasWordTiming': false,
          if (durationSeconds != null && durationSeconds > 0) 'duration': durationSeconds.round(),
        },
      ),
    );
    final failure = errorEnvelopeMessage(res.data);
    if (failure != null) {
      throw ApiException(message: failure, kind: ApiErrorKind.server, data: res.data);
    }
    return Track.fromJson(unwrapObject(res.data));
  }

  /// `GET /api/v1/music/trending`.
  Future<List<Track>> trending({int limit = 10}) async {
    final res = await guardApi(
      () => _dio.get<Object?>('/api/v1/music/trending', queryParameters: {'limit': limit}),
    );
    return _tracks(unwrapList(res.data));
  }

  /// `GET /api/v1/artists/with-music`: only artists that have songs, counted
  /// server-side.
  Future<List<ArtistGroup>> artistsWithMusic() async {
    final res = await guardApi(() => _dio.get<Object?>('/api/v1/artists/with-music'));
    return unwrapList(res.data).map(ArtistGroup.fromJson).where((a) => a.id.isNotEmpty).toList();
  }

  /// `GET /api/v1/playlists/list`.
  Future<List<Playlist>> playlists() async {
    final res = await guardApi(() => _dio.get<Object?>('/api/v1/playlists/list'));
    return unwrapList(res.data).map(Playlist.fromJson).where((p) => p.id.isNotEmpty).toList();
  }

  /// `GET /api/v1/playlists/:id`, with its tracks.
  Future<Playlist> playlist(String id) async {
    final res = await guardApi(() => _dio.get<Object?>('/api/v1/playlists/$id'));
    return Playlist.fromJson(unwrapObject(res.data));
  }

  /// `POST /api/v1/playlists/create`. Blank fields are left out.
  Future<Playlist> createPlaylist({
    required String name,
    String? description,
    bool? isPublic,
  }) async {
    final res = await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/playlists/create',
        data: {
          'name': name,
          if (description != null && description.trim().isNotEmpty) 'description': description,
          'isPublic': ?isPublic,
        },
      ),
    );
    return Playlist.fromJson(unwrapObject(res.data));
  }

  /// `PATCH /api/v1/playlists/:id`.
  Future<void> updatePlaylist(String id, {String? name, String? description}) async {
    await guardApi(
      () => _dio.patch<Object?>(
        '/api/v1/playlists/$id',
        data: {'name': ?name, 'description': ?description},
      ),
    );
  }

  /// `DELETE /api/v1/playlists/delete/:id`.
  Future<void> deletePlaylist(String id) async {
    await guardApi(() => _dio.delete<Object?>('/api/v1/playlists/delete/$id'));
  }

  /// `POST /api/v1/playlists/:id/tracks`.
  Future<void> addTrack(String playlistId, String musicId) async {
    await guardApi(
      () => _dio.post<Object?>('/api/v1/playlists/$playlistId/tracks', data: {'musicId': musicId}),
    );
  }

  /// `DELETE /api/v1/playlists/:id/tracks/:musicId`.
  Future<void> removeTrack(String playlistId, String musicId) async {
    await guardApi(() => _dio.delete<Object?>('/api/v1/playlists/$playlistId/tracks/$musicId'));
  }

  /// `PATCH /api/v1/playlists/:id` with the new `trackOrder`.
  Future<void> reorderTracks(String playlistId, List<String> musicIds) async {
    await guardApi(
      () => _dio.patch<Object?>(
        '/api/v1/playlists/$playlistId',
        data: {
          'trackOrder': [
            for (final (i, id) in musicIds.indexed) {'musicId': id, 'order': i},
          ],
        },
      ),
    );
  }

  /// `GET /api/v1/music/liked`. The list is under `data` or `data.items`.
  Future<List<Track>> liked({int limit = 50}) async {
    final res = await guardApi(
      () => _dio.get<Object?>('/api/v1/music/liked', queryParameters: {'limit': limit}),
    );
    final data = unwrapData(res.data);
    final items = data is Map ? data['items'] : data;
    return _tracks([if (items is List) ...items.whereType<Json>()], allowKaraoke: false);
  }

  /// `POST /api/v1/music/:id/like`. The server toggles; returns whether the
  /// song is liked now.
  Future<bool> toggleLike(String musicId) async {
    final res = await guardApi(() => _dio.post<Object?>('/api/v1/music/$musicId/like'));
    final data = unwrapData(res.data);
    return data is Map && data['liked'] == true;
  }

  /// `GET /api/v1/music/:id/stream`: the HLS URL, or null when the server has
  /// none (the player then falls back to the file URL). Never throws: a
  /// failure here shouldn't stop a song that has a file.
  Future<String?> streamUrl(String musicId) async {
    try {
      final res = await guardApi(() => _dio.get<Object?>('/api/v1/music/$musicId/stream'));
      final data = unwrapData(res.data);
      final url = data is Map ? data['hlsUrl'] : null;
      return url is String && url.isNotEmpty ? resolveImageUrl(url) : null;
    } on Object {
      return null;
    }
  }

  List<Track> _tracks(List<Json> items, {bool allowKaraoke = true}) => [
    for (final json in items)
      if (isMusicRecord(json, allowKaraoke: allowKaraoke))
        if (Track.fromJson(json) case final t when t.id.isNotEmpty) t,
  ];
}
