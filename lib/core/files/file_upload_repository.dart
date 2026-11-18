import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/env.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/json.dart';

final fileUploadRepositoryProvider = Provider(
  (ref) => FileUploadRepository(ref.watch(dioProvider)),
);

/// A file the API has registered. [id] is what a message refers to.
class UploadedFile {
  const UploadedFile({required this.id, required this.fileUrl});

  final String id;
  final String fileUrl;
}

/// How much of a file has gone up to storage: [sent] of [total] bytes.
typedef UploadProgressCallback = void Function(int sent, int total);

/// Uploads through a presigned S3 URL, then registers the file. RN
/// `utils/s3util.ts` `uploadToS3` with `services/api/file.service.ts`.
class FileUploadRepository {
  FileUploadRepository(this._dio, {Dio? storage, String? cdnUrl})
    : _storage = storage ?? Dio(),
      _cdnUrl = cdnUrl ?? Env.cdnUrl;

  final Dio _dio;

  /// Talks to S3. Not [_dio]: its auth header would be sent to S3 too, which
  /// rejects a request that carries a second credential next to the presigned
  /// signature.
  final Dio _storage;
  final String _cdnUrl;

  /// Uploads [file] as [contentType] and registers it under [filename].
  ///
  /// [category] is one of the API's upload categories (`recordings`,
  /// `images`, `videos`, `uploads`); it picks the size limit.
  ///
  /// [onProgress] hears how much of the file has gone to storage; registering
  /// it afterwards is a short request with no progress of its own. Cancelling
  /// [cancelToken] stops whichever step is running, with an [ApiException] of
  /// kind [ApiErrorKind.cancelled].
  Future<UploadedFile> upload(
    File file, {
    required String category,
    required String contentType,
    required String filename,
    UploadProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    final length = await _length(file);
    // The presign signs the length, and S3 holds the upload to exactly it.
    final target = await _uploadUrl('/api/v1/files/get-upload-url', {
      'category': category,
      'contentType': contentType,
      'contentLength': length,
    }, cancelToken: cancelToken);
    await _put(
      target.url,
      file,
      contentType: contentType,
      length: length,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    return _register(
      '/api/v1/files',
      key: target.key,
      filename: filename,
      cancelToken: cancelToken,
    );
  }

  /// Uploads a sung take to the music library and registers it there, which
  /// is where the studio looks up the id an `audio_chunk` names. A take filed
  /// through [upload] lands in the general file table instead, and the studio
  /// can't merge it. [prefix] is the song id, as RN `uploadRecording` passes
  /// it (`isMusic` in `utils/s3util.ts`).
  Future<UploadedFile> uploadMusic(
    File file, {
    required String contentType,
    required String filename,
    String? prefix,
  }) async {
    final length = await _length(file);
    final target = await _uploadUrl('/api/v1/music-library/get-upload-url', {
      'contentType': contentType,
      'contentLength': length,
      'prefix': ?prefix,
    });
    await _put(target.url, file, contentType: contentType, length: length);
    return _register('/api/v1/music-library', key: target.key, filename: filename);
  }

  Future<int> _length(File file) async {
    final length = await file.length();
    if (length == 0) {
      throw ApiException(message: 'Could not read the file to upload', kind: ApiErrorKind.unknown);
    }
    return length;
  }

  /// `POST <path>` → `{ message, data: <url>, key }`.
  Future<({String url, String key})> _uploadUrl(
    String path,
    Json body, {
    CancelToken? cancelToken,
  }) async {
    final res = await guardApi(
      () => _dio.post<Object?>(path, data: body, cancelToken: cancelToken),
    );
    return parseUploadUrl(res.data);
  }

  Future<void> _put(
    String url,
    File file, {
    required String contentType,
    required int length,
    UploadProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    onProgress?.call(0, length);
    await guardApi(
      () => _storage.put<Object?>(
        url,
        data: file.openRead(),
        cancelToken: cancelToken,
        // Dio's own total is -1 for a stream body; the length is known here.
        onSendProgress: onProgress == null ? null : (sent, _) => onProgress(sent, length),
        options: Options(
          // Both are signed into the URL. The length also has to be set by
          // hand: a stream body has no length of its own.
          headers: {Headers.contentLengthHeader: length, Headers.contentTypeHeader: contentType},
          // S3 answers a refusal with XML; keep it as text.
          responseType: ResponseType.plain,
        ),
      ),
    );
  }

  /// `POST <path>`, so the API knows the object and hands back an id.
  Future<UploadedFile> _register(
    String path, {
    required String key,
    required String filename,
    CancelToken? cancelToken,
  }) async {
    final fileUrl = cdnUrlFor(key);
    final res = await guardApi(
      () => _dio.post<Object?>(
        path,
        data: {'fileUrl': fileUrl, 'filename': filename},
        cancelToken: cancelToken,
      ),
    );
    final saved = parseSavedFile(res.data);
    final id = saved.id;
    if (id == null) {
      throw ApiException(
        message: errorEnvelopeMessage(res.data) ?? 'The upload could not be registered',
        kind: ApiErrorKind.server,
        data: res.data,
      );
    }
    return UploadedFile(id: id, fileUrl: saved.fileUrl ?? fileUrl);
  }

  /// RN `buildCdnUrl`: the CDN base joined to an S3 key.
  String cdnUrlFor(String key) {
    if (_cdnUrl.isEmpty) {
      throw ApiException(message: 'CDN_URL is not configured', kind: ApiErrorKind.unknown);
    }
    final base = _cdnUrl.endsWith('/') ? _cdnUrl.substring(0, _cdnUrl.length - 1) : _cdnUrl;
    return '$base/${key.startsWith('/') ? key.substring(1) : key}';
  }

  /// The body is `{ data: <url string>, key }`, so [unwrapData] would be wrong
  /// here: `data` is the URL itself.
  static ({String url, String key}) parseUploadUrl(Object? body) {
    final url = body is Map ? body['data'] : null;
    final key = body is Map ? body['key'] : null;
    if (url is! String || url.isEmpty || key is! String || key.isEmpty) {
      throw ApiException(
        message: errorEnvelopeMessage(body) ?? 'Could not get an upload link',
        kind: ApiErrorKind.server,
        data: body,
      );
    }
    return (url: url, key: key);
  }

  /// RN `resolveSavedFile`: the record sits at `file`, `data.file`, `data` or
  /// the root, depending on the endpoint.
  static ({String? id, String? fileUrl}) parseSavedFile(Object? body) {
    Json? asJson(Object? v) => v is Map<String, dynamic> ? v : null;
    String? text(Object? v) => v is String && v.isNotEmpty ? v : null;

    final root = asJson(body);
    final data = asJson(root?['data']);
    for (final candidate in [asJson(root?['file']), asJson(data?['file']), data, root]) {
      final id = text(candidate?['id']);
      final fileUrl = text(candidate?['fileUrl']);
      if (id != null || fileUrl != null) return (id: id, fileUrl: fileUrl);
    }
    return (id: null, fileUrl: null);
  }
}
