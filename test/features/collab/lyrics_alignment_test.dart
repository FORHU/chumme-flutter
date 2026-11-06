import 'dart:convert';
import 'dart:typed_data';

import 'package:chumme/features/collab/data/lyrics_alignment.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Answers each request from [respond] and keeps it in [requests].
class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.respond);

  final ResponseBody Function(RequestOptions options) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

Map<String, Object> _word(String text, double start, double end) => {
  'text': text,
  'start': start,
  'end': end,
  'type': 'word',
};

void main() {
  late _StubAdapter api;

  LyricsAligner aligner(ResponseBody Function(RequestOptions) respond) {
    api = _StubAdapter(respond);
    return LyricsAligner(Dio(BaseOptions(baseUrl: 'https://api.test'))..httpClientAdapter = api);
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('times the lines from the API word timings and caches them', () async {
    final a = aligner(
      (_) => _json({
        'words': [
          _word('Hello', 1, 1.5),
          {'text': ' ', 'start': 1.5, 'end': 2.0, 'type': 'spacing'},
          _word('world', 2, 2.5),
          _word('Goodbye', 4, 5),
        ],
      }),
    );

    final segments = await a.syncedSegments(
      songId: 'song-1',
      lyricText: 'Hello world\n\nGoodbye',
      languageCode: 'en',
    );

    final request = api.requests.single;
    expect(request.method, 'GET');
    expect(request.path, '/api/v1/music/song-1/word-timings');
    expect(request.queryParameters, {'languageCode': 'en'});
    expect(request.uri.host, 'api.test', reason: 'never ElevenLabs directly');
    expect(request.headers.containsKey('xi-api-key'), isFalse);
    expect(request.receiveTimeout, const Duration(minutes: 3));
    expect(
      [for (final s in segments!) (s.text, s.startTime, s.endTime)],
      [('Hello world', 1.0, 2.5), ('Goodbye', 4.0, 5.0)],
    );

    final again = await a.syncedSegments(songId: 'song-1', lyricText: 'Hello world\nGoodbye');
    expect(again!.map((s) => s.text), ['Hello world', 'Goodbye']);
    expect(api.requests, hasLength(1), reason: 'the second answer came from the cache');
  });

  test('leaves out the language when the song has none', () async {
    final a = aligner(
      (_) => _json({
        'data': {
          'words': [_word('Hi', 0, 1)],
        },
      }),
    );
    final segments = await a.syncedSegments(songId: 's', lyricText: 'Hi');
    expect(api.requests.single.queryParameters, isEmpty);
    expect(segments!.single.text, 'Hi', reason: 'a body wrapped in data is read too');
  });

  test('an API without the endpoint leaves the lyrics as they were', () async {
    final a = aligner((_) => _json({'message': 'Cannot GET'}, 404));
    expect(await a.syncedSegments(songId: 's', lyricText: 'Hi'), isNull);
    expect(await a.cached('s'), isNull);
  });

  test('no words leaves the lyrics as they were', () async {
    final a = aligner((_) => _json({'words': <Object>[]}));
    expect(await a.syncedSegments(songId: 's', lyricText: 'Hi'), isNull);
  });

  test('blank lyrics ask the API nothing', () async {
    final a = aligner((_) => _json({}));
    expect(await a.syncedSegments(songId: 's', lyricText: ' \n '), isNull);
    expect(api.requests, isEmpty);
  });

  test('forget drops the cached timings', () async {
    final a = aligner(
      (_) => _json({
        'words': [_word('Hi', 0, 1)],
      }),
    );
    await a.syncedSegments(songId: 's', lyricText: 'Hi');
    await LyricsAligner.forget('s');
    expect(await a.cached('s'), isNull);
  });
}
