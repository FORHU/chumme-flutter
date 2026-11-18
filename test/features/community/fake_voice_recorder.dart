import 'dart:async';
import 'dart:io';

import 'package:chumme/core/files/file_upload_repository.dart';
import 'package:chumme/features/community/providers/voice_recording.dart';
import 'package:dio/dio.dart';

/// Records calls in [log]; a test plays the microphone with [level]. [allowed]
/// is the answer to the permission prompt.
class FakeVoiceRecorder implements VoiceRecorder {
  final log = <String>[];
  final _levels = StreamController<double>.broadcast(sync: true);
  bool allowed = true;
  bool disposed = false;

  /// What [stop] returns: the take's file.
  String? file = 'take.m4a';

  @override
  Future<bool> start() async {
    log.add('start');
    return allowed;
  }

  @override
  Stream<double> get levels => _levels.stream;

  @override
  Future<String?> stop() async {
    log.add('stop');
    return file;
  }

  @override
  Future<void> cancel() async => log.add('cancel');

  @override
  Future<void> dispose() async => disposed = true;

  void level(double dbfs) => _levels.add(dbfs);
}

/// Answers [upload] without touching the network or the file. Every call is
/// recorded in [uploads].
class FakeFileUploadRepository extends FileUploadRepository {
  FakeFileUploadRepository() : super(Dio());

  /// [category] is `music` for an [uploadMusic], whose prefix goes in
  /// [musicPrefixes].
  final uploads = <({String path, String category, String contentType, String filename})>[];
  final musicPrefixes = <String?>[];
  Future<UploadedFile> Function() answer = () async =>
      const UploadedFile(id: 'file-1', fileUrl: 'https://cdn.test/recordings/take.m4a');

  /// What the last [upload] was handed, so a test can report progress and
  /// see a cancel.
  UploadProgressCallback? onProgress;
  CancelToken? cancelToken;

  @override
  Future<UploadedFile> upload(
    File file, {
    required String category,
    required String contentType,
    required String filename,
    UploadProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) {
    uploads.add((
      path: file.path,
      category: category,
      contentType: contentType,
      filename: filename,
    ));
    this.onProgress = onProgress;
    this.cancelToken = cancelToken;
    return answer();
  }

  @override
  Future<UploadedFile> uploadMusic(
    File file, {
    required String contentType,
    required String filename,
    String? prefix,
  }) {
    uploads.add((path: file.path, category: 'music', contentType: contentType, filename: filename));
    musicPrefixes.add(prefix);
    return answer();
  }
}
