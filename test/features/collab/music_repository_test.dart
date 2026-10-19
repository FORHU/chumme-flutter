import 'dart:convert';
import 'dart:typed_data';

import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/features/collab/data/lyrics_models.dart';
import 'package:chumme/features/collab/data/music_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers each request from [respond] and keeps what was sent.
class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.respond);

  final Object Function(RequestOptions options) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(respond(options)),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// `GET /music/:id` as the server answers it, lyrics on the audio file.
Map<String, Object?> _song({Object? transcription, Object? duration = 241, String? cover}) => {
  'data': {
    'id': 'm9',
    'title': 'The Script - The Man Who Cant Be Moved',
    'duration': duration,
    'musicFile': {
      'fileUrl': 'cdn.test/song.mp3',
      'metaData': {'transcription': ?transcription, 'coverUrl': ?cover},
    },
  },
};

void main() {
  late _StubAdapter api;
  late MusicRepository repo;

  void serve(Object Function(RequestOptions o) respond) {
    api = _StubAdapter(respond);
    repo = MusicRepository(Dio(BaseOptions(baseUrl: 'https://api.test'))..httpClientAdapter = api);
  }

  RequestOptions only(String method) => api.requests.singleWhere((r) => r.method == method);
  Map<String, dynamic> sent(String method) => only(method).data as Map<String, dynamic>;

  group('createMusic', () {
    setUp(
      () => serve(
        (_) => {
          'data': {'id': 'm9', 'title': 'Sisqo - Incomplete'},
        },
      ),
    );

    test('timed lyrics go up as segments, flagged as timed', () async {
      final track = await repo.createMusic(
        musicFileId: 'file-1',
        title: 'Sisqo - Incomplete',
        lyrics: '(0:05) A (0:10) B (0:12)',
        durationSeconds: 273.6,
      );

      expect(track.title, 'Incomplete');
      expect(only('POST').path, '/api/v1/music/create');
      expect(sent('POST')['musicFileId'], 'file-1');
      expect(sent('POST')['duration'], 274);
      expect(sent('POST')['hasWordTiming'], isTrue);
      expect(sent('POST')['meta_data'], {
        'transcription': parseTimedLyrics('(0:05) A (0:10) B (0:12)')!.toTranscription(),
      });
    });

    test('plain lyrics go up as text, as RN sends them', () async {
      await repo.createMusic(musicFileId: 'file-1', title: 'T', lyrics: ' Line one\nLine two ');

      expect(sent('POST')['hasWordTiming'], isFalse);
      expect(sent('POST')['meta_data'], {
        'transcription': {'text': 'Line one\nLine two'},
      });
    });

    test('no lyrics, no transcription', () async {
      await repo.createMusic(musicFileId: 'file-1', title: 'T', lyrics: '  ');

      expect(sent('POST')['meta_data'], isEmpty);
      expect(sent('POST').containsKey('hasWordTiming'), isFalse);
    });

    test('the cover goes in meta_data, with lyrics or without', () async {
      await repo.createMusic(musicFileId: 'file-1', title: 'T', coverUrl: 'https://cdn.test/c.jpg');
      expect(sent('POST')['meta_data'], {'coverUrl': 'https://cdn.test/c.jpg'});

      api.requests.clear();
      await repo.createMusic(
        musicFileId: 'file-1',
        title: 'T',
        lyrics: 'Line one',
        coverUrl: 'https://cdn.test/c.jpg',
      );
      expect(sent('POST')['meta_data'], {
        'transcription': {'text': 'Line one'},
        'coverUrl': 'https://cdn.test/c.jpg',
      });
    });
  });

  group('lyricsForEditing', () {
    test('timed lyrics come back with their times, with the song length', () async {
      serve(
        (_) => _song(
          transcription: {
            'text': 'A\nB',
            'segments': [
              {'id': 0, 'start': 9, 'end': 14, 'text': 'A'},
              {'id': 1, 'start': 14, 'text': 'B'},
            ],
          },
        ),
      );

      final song = await repo.lyricsForEditing('m9');
      expect(only('GET').path, '/api/v1/music/m9');
      expect(song.lyrics, '(0:09) A\n(0:14) B');
      expect(song.durationSeconds, 241);
    });

    test('a song without lyrics edits from empty', () async {
      serve((_) => _song(duration: null));
      final song = await repo.lyricsForEditing('m9');
      expect(song.lyrics, '');
      expect(song.durationSeconds, isNull);
    });
  });

  group('updateLyrics', () {
    test('patches the song, then checks the server kept them', () async {
      final timed = parseTimedLyrics('(0:05) A (0:10) B')!;
      serve(
        (o) => o.method == 'PATCH'
            ? {'message': 'Music updated'}
            : _song(transcription: timed.toTranscription()),
      );

      await repo.updateLyrics('m9', '(0:05) A (0:10) B');

      expect(api.requests.map((r) => '${r.method} ${r.path}'), [
        'GET /api/v1/music/m9',
        'PATCH /api/v1/music/update/m9',
        'GET /api/v1/music/m9',
      ]);
      expect(sent('PATCH'), {
        'meta_data': {'transcription': timed.toTranscription()},
        'hasWordTiming': true,
      });
    });

    test('keeps the cover the song has', () async {
      serve(
        (o) => o.method == 'PATCH'
            ? {'message': 'Music updated'}
            : _song(transcription: {'text': 'New lyrics'}, cover: 'https://cdn.test/c.jpg'),
      );

      await repo.updateLyrics('m9', 'New lyrics');
      expect(sent('PATCH')['meta_data'], {
        'transcription': {'text': 'New lyrics'},
        'coverUrl': 'https://cdn.test/c.jpg',
      });

      serve(
        (o) => o.method == 'PATCH' ? {'message': 'ok'} : _song(cover: 'https://cdn.test/c.jpg'),
      );
      await repo.updateLyrics('m9', '');
      expect(sent('PATCH')['meta_data'], {
        'transcription': {'text': ''},
        'coverUrl': 'https://cdn.test/c.jpg',
      });
    });

    test('says so when the server did not keep them', () async {
      serve(
        (o) => o.method == 'PATCH'
            ? {'message': 'Music updated'}
            : _song(transcription: {'text': 'the old lyrics'}),
      );

      await expectLater(
        repo.updateLyrics('m9', 'New lyrics'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            "The server didn't save the lyrics. Please try again.",
          ),
        ),
      );
    });

    test('empty clears them', () async {
      serve((o) => o.method == 'PATCH' ? {'message': 'ok'} : _song());

      await repo.updateLyrics('m9', '   ');

      expect(sent('PATCH'), {
        'meta_data': {
          'transcription': {'text': ''},
        },
        'hasWordTiming': false,
      });
    });

    test('a refusal in the body is an error', () async {
      serve((_) => {'statusCode': 403, 'message': 'Not your song'});

      await expectLater(
        repo.updateLyrics('m9', 'A'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Not your song')),
      );
      // Read for the cover, but not read back.
      expect(api.requests.map((r) => r.method), ['GET', 'PATCH']);
    });
  });

  group('playlist cover', () {
    setUp(
      () => serve(
        (_) => {
          'data': {'id': 'p1', 'name': 'Faves'},
        },
      ),
    );

    test('create sends it as imageUrl, and leaves out an empty one', () async {
      await repo.createPlaylist(name: 'Faves', imageUrl: 'https://cdn.test/p.jpg');
      expect(sent('POST')['imageUrl'], 'https://cdn.test/p.jpg');

      api.requests.clear();
      await repo.createPlaylist(name: 'Faves', imageUrl: '');
      expect(sent('POST').containsKey('imageUrl'), isFalse);
    });

    test('update sends a new one, an empty one to take it off, or none', () async {
      await repo.updatePlaylist('p1', imageUrl: 'https://cdn.test/p.jpg');
      expect(sent('PATCH'), {'imageUrl': 'https://cdn.test/p.jpg'});

      api.requests.clear();
      await repo.updatePlaylist('p1', imageUrl: '');
      expect(sent('PATCH'), {'imageUrl': ''});

      api.requests.clear();
      await repo.updatePlaylist('p1', name: 'Best of');
      expect(sent('PATCH'), {'name': 'Best of'});
    });
  });

  test('deleteMusic deletes by id', () async {
    serve((_) => {'message': 'Music deleted'});
    await repo.deleteMusic('m9');
    expect(only('DELETE').path, '/api/v1/music/delete/m9');
  });
}
