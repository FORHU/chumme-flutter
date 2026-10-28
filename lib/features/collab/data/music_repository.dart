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

  /// `GET /api/v1/music/:id`, for a shared song link. RN `getMusicById`.
  Future<Track> track(String id) async {
    final record = await _record(id);
    final track = Track.fromJson(record);
    if (!isMusicRecord(record) || track.id.isEmpty) {
      throw ApiException(message: 'Song not found', kind: ApiErrorKind.server, data: record);
    }
    return track;
  }

  /// `POST /api/v1/music/create`: registers an uploaded audio file as a song.
  /// [musicFileId] is what `FileUploadRepository.uploadMusic` handed back.
  /// [lyrics] are stored as the transcription the karaoke screen scrolls. With
  /// timestamps typed in ("(0:09) Going back…") they go up as timed
  /// `segments`, so karaoke follows them on every device; without, as plain
  /// text, spread evenly. RN `uploadMusicWithLyrics`, which only sends text.
  ///
  /// [coverUrl] is the picture that was embedded in the audio file, uploaded
  /// as an image. Songs have no cover field, so it goes in `meta_data` next to
  /// the lyrics, where [Track.fromJson] reads it back.
  ///
  /// Throws [FormatException] if the times go backwards; check with
  /// [parseTimedLyrics] first.
  Future<Track> createMusic({
    required String musicFileId,
    required String title,
    String? lyrics,
    double? durationSeconds,
    String? coverUrl,
  }) async {
    final text = lyrics?.trim() ?? '';
    final res = await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/music/create',
        data: {
          'musicFileId': musicFileId,
          'title': title,
          'release_date': DateTime.now().toUtc().toIso8601String(),
          if (text.isEmpty)
            'meta_data': {songCoverKey: ?coverUrl}
          else
            ..._lyricsFields(text, coverUrl: coverUrl),
          if (durationSeconds != null && durationSeconds > 0) 'duration': durationSeconds.round(),
        },
      ),
    );
    _throwIfErrorEnvelope(res.data);
    return Track.fromJson(unwrapObject(res.data));
  }

  /// A song's lyrics as the editor shows them (see [editableLyrics]), and its
  /// length, to check typed times against. `GET /api/v1/music/:id`.
  Future<({String lyrics, double? durationSeconds})> lyricsForEditing(String id) async {
    final record = await _record(id);
    final duration = record['duration'];
    return (
      lyrics: editableLyrics(_transcriptionOf(record)),
      durationSeconds: duration is num && duration > 0 ? duration.toDouble() : null,
    );
  }

  /// `PATCH /api/v1/music/update/:id` with new lyrics, in the shape
  /// [createMusic] sends them; empty clears them. The update's reply doesn't
  /// say what was stored, so the song is read back, and an [ApiException]
  /// thrown if the lyrics didn't take.
  ///
  /// The `meta_data` sent can replace the file's metadata whole, so the
  /// song's cover is read first and sent again with the lyrics.
  ///
  /// Throws [FormatException] if the times go backwards.
  Future<void> updateLyrics(String id, String lyrics) async {
    final text = lyrics.trim();
    final cover = songFileMetaData(await _record(id))?[songCoverKey];
    final coverUrl = cover is String && cover.isNotEmpty ? cover : null;
    final fields = text.isEmpty
        ? {
            'meta_data': {
              'transcription': {'text': ''},
              songCoverKey: ?coverUrl,
            },
            'hasWordTiming': false,
          }
        : _lyricsFields(text, coverUrl: coverUrl);
    final res = await guardApi(() => _dio.patch<Object?>('/api/v1/music/update/$id', data: fields));
    _throwIfErrorEnvelope(res.data);

    final sent = ((fields['meta_data'] as Map)['transcription'] as Map)['text'] as String;
    final stored = _transcriptionOf(await _record(id))?['text'];
    if ((stored is String ? stored.trim() : '') != sent.trim()) {
      throw ApiException(
        message: "The server didn't save the lyrics. Please try again.",
        kind: ApiErrorKind.server,
      );
    }
  }

  /// `DELETE /api/v1/music/delete/:id`: the song is gone for everyone.
  Future<void> deleteMusic(String id) async {
    final res = await guardApi(() => _dio.delete<Object?>('/api/v1/music/delete/$id'));
    _throwIfErrorEnvelope(res.data);
  }

  /// `meta_data.transcription` and `hasWordTiming` for [text]: timed
  /// `segments` when it carries timestamps ("(0:09) Going back…"), so karaoke
  /// follows them on every device, else plain text, spread evenly.
  /// `hasWordTiming` is what the server's own timed songs carry.
  static Json _lyricsFields(String text, {String? coverUrl}) {
    final timed = parseTimedLyrics(text);
    return {
      'meta_data': {
        'transcription': timed?.toTranscription() ?? {'text': text},
        songCoverKey: ?coverUrl,
      },
      'hasWordTiming': timed != null,
    };
  }

  /// The song record. `GET /api/v1/music/:id`.
  Future<Json> _record(String id) async {
    final res = await guardApi(() => _dio.get<Object?>('/api/v1/music/$id'));
    return unwrapObject(res.data);
  }

  /// The transcription, on the audio file's metadata where `/music/create`
  /// puts it, or copied to the record's root as `GET /music/:id` also has it.
  static Json? _transcriptionOf(Json record) {
    final transcription = songFileMetaData(record)?['transcription'] ?? record['transcription'];
    return transcription is Map<String, dynamic> ? transcription : null;
  }

  static void _throwIfErrorEnvelope(Object? body) {
    final failure = errorEnvelopeMessage(body);
    if (failure != null) {
      throw ApiException(message: failure, kind: ApiErrorKind.server, data: body);
    }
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

  /// `POST /api/v1/playlists/create`. Blank fields are left out. [imageUrl]
  /// is the cover, an uploaded image.
  Future<Playlist> createPlaylist({
    required String name,
    String? description,
    bool? isPublic,
    String? imageUrl,
  }) async {
    final res = await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/playlists/create',
        data: {
          'name': name,
          if (description != null && description.trim().isNotEmpty) 'description': description,
          'isPublic': ?isPublic,
          if (imageUrl != null && imageUrl.isNotEmpty) 'imageUrl': imageUrl,
        },
      ),
    );
    return Playlist.fromJson(unwrapObject(res.data));
  }

  /// `PATCH /api/v1/playlists/:id`. Null leaves a field as it is; an empty
  /// [imageUrl] takes the cover off, and the first song's shows instead.
  Future<void> updatePlaylist(
    String id, {
    String? name,
    String? description,
    String? imageUrl,
  }) async {
    await guardApi(
      () => _dio.patch<Object?>(
        '/api/v1/playlists/$id',
        data: {'name': ?name, 'description': ?description, 'imageUrl': ?imageUrl},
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
  /// An item may be the like itself with the song under `music` (or
  /// `track`); the song is read from there, so its id and title are the
  /// song's and not the like's.
  Future<List<Track>> liked({int limit = 50}) async {
    final res = await guardApi(
      () => _dio.get<Object?>('/api/v1/music/liked', queryParameters: {'limit': limit}),
    );
    final data = unwrapData(res.data);
    final items = data is Map ? data['items'] : data;
    return _tracks([
      if (items is List)
        for (final item in items.whereType<Json>())
          switch (item['music'] ?? item['track']) {
            final Json song => song,
            _ => item,
          },
    ], allowKaraoke: false);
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
