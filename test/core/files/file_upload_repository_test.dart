import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/files/file_upload_repository.dart';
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
    // Read the body as a real connection would; that is what drives Dio's
    // send progress.
    await requestStream?.drain<void>();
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
  late File file;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('upload_test');
    file = File('${dir.path}/take.m4a')..writeAsBytesSync(List.filled(1234, 7));
  });
  tearDown(() => dir.deleteSync(recursive: true));

  group('upload', () {
    late _StubAdapter api;
    late _StubAdapter s3;
    late FileUploadRepository repo;

    setUp(() {
      api = _StubAdapter(
        (o) => switch (o.path) {
          '/api/v1/files/get-upload-url' => _json({
            'message': 'ok',
            'data': 'https://bucket.s3.test/recordings/abc.m4a?sig=1',
            'key': 'recordings/abc.m4a',
          }),
          '/api/v1/files' || '/api/v1/music-library' => _json({
            'data': {'id': 'file-9', 'fileUrl': 'https://cdn.test/recordings/abc.m4a'},
          }),
          '/api/v1/music-library/get-upload-url' => _json({
            'message': 'ok',
            'data': 'https://bucket.s3.test/recordings/abc.m4a?sig=1',
            'key': 'recordings/abc.m4a',
          }),
          _ => _json({'message': 'no route'}, 404),
        },
      );
      s3 = _StubAdapter((_) => ResponseBody.fromString('', 200));
      repo = FileUploadRepository(
        Dio(BaseOptions(baseUrl: 'https://api.test'))..httpClientAdapter = api,
        storage: Dio()..httpClientAdapter = s3,
        cdnUrl: 'https://cdn.test/',
      );
    });

    test('presigns, puts the bytes to S3, then registers the CDN url', () async {
      final uploaded = await repo.upload(
        file,
        category: 'recordings',
        contentType: 'audio/mp4',
        filename: 'take.m4a',
      );

      expect(uploaded.id, 'file-9');
      expect(uploaded.fileUrl, 'https://cdn.test/recordings/abc.m4a');

      expect(api.requests.map((r) => r.path), ['/api/v1/files/get-upload-url', '/api/v1/files']);
      expect(api.requests[0].data, {
        'category': 'recordings',
        'contentType': 'audio/mp4',
        'contentLength': 1234,
      });
      expect(api.requests[1].data, {
        'fileUrl': 'https://cdn.test/recordings/abc.m4a',
        'filename': 'take.m4a',
      });

      final put = s3.requests.single;
      expect(put.method, 'PUT');
      expect(put.uri.toString(), 'https://bucket.s3.test/recordings/abc.m4a?sig=1');
      expect(put.headers[Headers.contentLengthHeader], 1234);
      expect(put.headers[Headers.contentTypeHeader], 'audio/mp4');
    });

    test('uploadMusic presigns and registers through the music library', () async {
      final uploaded = await repo.uploadMusic(
        file,
        contentType: 'audio/mp4',
        filename: 'take.m4a',
        prefix: 'song-1',
      );

      expect(uploaded.id, 'file-9');
      expect(api.requests.map((r) => r.path), [
        '/api/v1/music-library/get-upload-url',
        '/api/v1/music-library',
      ]);
      expect(api.requests[0].data, {
        'contentType': 'audio/mp4',
        'contentLength': 1234,
        'prefix': 'song-1',
      });
      expect(api.requests[1].data, {
        'fileUrl': 'https://cdn.test/recordings/abc.m4a',
        'filename': 'take.m4a',
      });
      expect(s3.requests.single.method, 'PUT');
    });

    test('S3 gets no auth header: it would clash with the presigned signature', () async {
      await repo.upload(file, category: 'recordings', contentType: 'audio/mp4', filename: 'a.m4a');
      expect(
        s3.requests.single.headers.keys.map((k) => k.toLowerCase()),
        isNot(contains('authorization')),
      );
    });

    test('an S3 refusal fails the upload before anything is registered', () async {
      s3 = _StubAdapter((_) => ResponseBody.fromString('<Error>AccessDenied</Error>', 403));
      repo = FileUploadRepository(
        Dio(BaseOptions(baseUrl: 'https://api.test'))..httpClientAdapter = api,
        storage: Dio()..httpClientAdapter = s3,
        cdnUrl: 'https://cdn.test/',
      );

      await expectLater(
        repo.upload(file, category: 'recordings', contentType: 'audio/mp4', filename: 'a.m4a'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
      );
      expect(api.requests.map((r) => r.path), ['/api/v1/files/get-upload-url']);
    });

    test('reports progress against the file size as the bytes go to S3', () async {
      final progress = <(int, int)>[];
      await repo.upload(
        file,
        category: 'videos',
        contentType: 'video/mp4',
        filename: 'clip.mp4',
        onProgress: (sent, total) => progress.add((sent, total)),
      );

      expect(progress.first, (0, 1234));
      expect(progress.last, (1234, 1234));
      expect(progress.every((p) => p.$2 == 1234), isTrue);
    });

    test('a cancelled token stops the upload before anything is registered', () async {
      final cancel = CancelToken()..cancel();

      await expectLater(
        repo.upload(
          file,
          category: 'videos',
          contentType: 'video/mp4',
          filename: 'clip.mp4',
          cancelToken: cancel,
        ),
        throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.cancelled)),
      );
      expect(api.requests.map((r) => r.path), isNot(contains('/api/v1/files')));
      expect(s3.requests, isEmpty);
    });

    test('an empty file is refused without calling the API', () async {
      file.writeAsBytesSync(const []);
      await expectLater(
        repo.upload(file, category: 'recordings', contentType: 'audio/mp4', filename: 'a.m4a'),
        throwsA(isA<ApiException>()),
      );
      expect(api.requests, isEmpty);
    });
  });

  group('parseUploadUrl', () {
    test('reads the URL from data and the key beside it', () {
      final r = FileUploadRepository.parseUploadUrl({'data': 'https://s3/x', 'key': 'a/b.m4a'});
      expect(r.url, 'https://s3/x');
      expect(r.key, 'a/b.m4a');
    });

    test('a body without them is an error, with the server’s words if it has any', () {
      expect(
        () => FileUploadRepository.parseUploadUrl({'message': 'x', 'statusCode': 400}),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', 'x')),
      );
      expect(() => FileUploadRepository.parseUploadUrl(null), throwsA(isA<ApiException>()));
    });
  });

  group('parseSavedFile', () {
    test('finds the record wherever the endpoint put it', () {
      for (final body in [
        {'id': 'f', 'fileUrl': 'u'},
        {
          'data': {'id': 'f', 'fileUrl': 'u'},
        },
        {
          'file': {'id': 'f', 'fileUrl': 'u'},
        },
        {
          'data': {
            'file': {'id': 'f', 'fileUrl': 'u'},
          },
        },
      ]) {
        expect(FileUploadRepository.parseSavedFile(body), (id: 'f', fileUrl: 'u'), reason: '$body');
      }
    });

    test('nothing usable gives nulls', () {
      expect(FileUploadRepository.parseSavedFile('nope'), (id: null, fileUrl: null));
    });
  });

  test('cdnUrlFor joins with exactly one slash', () {
    String join(String cdn, String key) => FileUploadRepository(Dio(), cdnUrl: cdn).cdnUrlFor(key);
    expect(join('https://c.test/', 'a/b'), 'https://c.test/a/b');
    expect(join('https://c.test', '/a/b'), 'https://c.test/a/b');
    expect(() => join('', 'a'), throwsA(isA<ApiException>()));
  });
}
