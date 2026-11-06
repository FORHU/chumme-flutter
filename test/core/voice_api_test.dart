import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/voice/voice_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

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

void main() {
  late Directory dir;
  late _StubAdapter api;

  VoiceApi voice(ResponseBody Function(RequestOptions) respond) {
    api = _StubAdapter(respond);
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))..httpClientAdapter = api;
    return VoiceApi(dio, tempDir: () async => dir);
  }

  setUp(() => dir = Directory.systemTemp.createTempSync('voice_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  group('speech', () {
    test('asks the API for the speech and saves the audio it sends', () async {
      final audio = List.generate(64, (i) => i);
      final file = await voice(
        (_) => ResponseBody.fromBytes(
          audio,
          200,
          headers: {
            Headers.contentTypeHeader: ['audio/mpeg'],
          },
        ),
      ).speech('**Hello** [there](https://x.test)');

      final request = api.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '/api/v1/voice/speech');
      expect(request.data, {'text': 'Hello there'});
      expect(request.uri.host, 'api.test', reason: 'never ElevenLabs directly');
      expect(request.headers.containsKey('xi-api-key'), isFalse);
      expect(file!.path, startsWith(dir.path));
      expect(file.readAsBytesSync(), audio);
    });

    test('says nothing, and asks for nothing, when only markdown is left', () async {
      final file = await voice((_) => _json({})).speech('![cover](https://x.test/a.png) **');
      expect(file, isNull);
      expect(api.requests, isEmpty);
    });

    test('a refusal is an ApiException', () async {
      final v = voice((_) => _json({'message': 'Too many requests'}, 429));
      await expectLater(
        v.speech('hi'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 429)),
      );
    });

    test('an empty body is an error, not a silent file', () async {
      final v = voice((_) => ResponseBody.fromBytes(const [], 200));
      await expectLater(v.speech('hi'), throwsFormatException);
    });
  });

  group('realtimeScribeToken', () {
    test('reads the token, bare or wrapped in data', () async {
      expect(await voice((_) => _json({'token': 'tok-1'})).realtimeScribeToken(), 'tok-1');
      expect(api.requests.single.method, 'POST');
      expect(api.requests.single.path, '/api/v1/voice/scribe-token');
      expect(
        await voice(
          (_) => _json({
            'data': {'token': 'tok-2'},
          }),
        ).realtimeScribeToken(),
        'tok-2',
      );
    });

    test('no token is an error', () async {
      await expectLater(voice((_) => _json({})).realtimeScribeToken(), throwsFormatException);
    });
  });

  test('realtimeScribeUri signs in with the token, not a key', () {
    final uri = VoiceApi.realtimeScribeUri('tok/+=', languageCode: 'en');
    expect(uri.scheme, 'wss');
    expect(uri.host, 'api.elevenlabs.io');
    expect(uri.path, '/v1/speech-to-text/realtime');
    expect(uri.queryParameters, {
      'model_id': 'scribe_v2_realtime',
      'token': 'tok/+=',
      'language_code': 'en',
    });
    expect(VoiceApi.realtimeScribeUri('t').queryParameters.containsKey('language_code'), isFalse);
  });

  test('speakableText drops images and emphasis and keeps link labels', () {
    expect(
      speakableText('# Hi _there_ ![x](y.png) see [the docs](https://d.test)'),
      'Hi there  see the docs',
    );
  });
}
