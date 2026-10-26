part of '../karaoke_controller.dart';

/// Getting a finished take to the room: S3, then `audio_chunk`. RN
/// `useVoiceCollector`.
mixin _Uploads on _KaraokeBase {
  String? _pendingUploadError;
  String? _lastUploadError;
  bool _hasUploaded = false;

  /// What happens to a finished take: it joins the list, and in a room it is
  /// uploaded.
  Future<void> _afterTake(String? path) async {
    if (!ref.mounted) return;
    if (path == null) {
      // The recorder wasn't capturing: it had stopped, or never started.
      // Staying silent here made takes seem to vanish.
      _flushUploadError(
        'No audio was captured for that take, so there was nothing to upload. Check microphone permission for Chumme and record again.',
      );
      return;
    }
    final take = _addTake(path);
    final songId = effectiveSongId;
    if (songId == null) {
      // Nothing to file the take under; saying nothing looked like it vanished.
      _flushUploadError(
        'That take could not be sent to the studio because no song was loaded yet. Wait for the track to load, then record again.',
      );
      return;
    }
    // Not awaited: it's an S3 round trip and then the server's ack, and the
    // user may already be starting the next take.
    unawaited(_uploadTake(take, songId));
  }

  Take _addTake(String path) {
    final now = clock.now().millisecondsSinceEpoch;
    final take = Take(id: '$now', path: path, seconds: state.recordingSeconds, timestampMs: now);
    state = state.copyWith(takes: [take, ...state.takes]);
    return take;
  }

  Future<void> _uploadTake(Take take, String songId) async {
    final startedAt = _recordingStartedAtMs != 0 ? _recordingStartedAtMs : take.timestampMs;
    final fileId = await _uploadMyVoice(take.path, songId, startedAt);
    if (!ref.mounted) return;
    if (fileId == null) {
      _flushUploadError(_lastUploadError ?? 'That take failed to upload. Please record it again.');
      return;
    }
    // Keep the server's id so this take can be deleted alone.
    state = state.copyWith(
      takes: [
        for (final t in state.takes)
          if (t.id == take.id) t.copyWith(uploaded: true, fileId: fileId) else t,
      ],
    );
  }

  /// Uploads a take to S3 and confirms it to the room with `audio_chunk`, which
  /// the server files as a temporary record to merge on Save. Both halves
  /// matter: the upload alone leaves nothing to merge. Returns the file's id,
  /// or null with the reason in [_lastUploadError]. RN `useVoiceCollector`.
  Future<String?> _uploadMyVoice(String path, String songId, int timestampMs) async {
    try {
      // An empty or header-only file uploads "successfully" and merges to
      // silence, so check it captured something first.
      final size = await ref.read(takeFileSizeProvider)(path);
      if (size < minRecordingBytes) {
        throw const _UploadFailure(
          'Nothing was recorded — check your microphone permission and try again.',
        );
      }

      if (ref.mounted) {
        state = state.copyWith(
          uploadPhase: UploadPhase.uploading,
          uploadMessage: 'Uploading your voice...',
        );
      }
      final uploaded = await ref
          .read(fileUploadRepositoryProvider)
          .uploadMusic(
            File(path),
            contentType: 'audio/mp4',
            filename: path.split(RegExp(r'[/\\]')).last,
            prefix: songId,
          );

      if (_socket?.connected != true) {
        throw const _UploadFailure(
          'Lost connection to the studio, so this take was not registered. Reconnect and record again.',
        );
      }
      // Wait for the ack, so a rejected chunk fails here and not later as
      // "No audio chunks found" on Save.
      final ackError = await _sendAudioChunk(uploaded.id, songId, timestampMs);
      if (ackError != null) {
        Log.error('[Karaoke] Audio chunk rejected by the server: $ackError');
        throw _UploadFailure(ackError);
      }

      _hasUploaded = true;
      _lastUploadError = null;
      if (ref.mounted) {
        state = state.copyWith(
          uploadPhase: UploadPhase.complete,
          uploadMessage: 'Recording completed',
        );
      }
      return uploaded.id;
    } on Object catch (e, st) {
      final reason = switch (e) {
        _UploadFailure(:final message) => message,
        ApiException(:final message) => message,
        _ => 'Upload failed',
      };
      Log.error('[Karaoke] Upload failed', e, st);
      _lastUploadError = reason;
      if (ref.mounted) {
        state = state.copyWith(uploadPhase: UploadPhase.error, uploadMessage: '');
      }
      return null;
    }
  }

  /// Null once the server accepts the chunk, else why not. Every server path
  /// answers, so silence means it never landed.
  Future<String?> _sendAudioChunk(String fileId, String songId, int timestampMs) {
    final done = Completer<String?>();
    _socket!.emitWithAck(
      StudioEvents.audioChunk,
      {
        'studioId': args.studioId,
        'chunk': {'fileId': fileId},
        'userId': _userId,
        'musicId': songId,
        'timestamp': timestampMs,
      },
      (response) {
        final reply = response is List ? response.firstOrNull : response;
        final error = reply is Map ? reply['error'] : null;
        if (!done.isCompleted) done.complete(error == null ? null : '$error');
      },
    );
    return done.future.timeout(
      audioChunkAckTimeout,
      onTimeout: () =>
          'The server never confirmed your take. Check your connection and record again.',
    );
  }

  /// Reports a failed upload, but not on top of a take in progress: the
  /// failure is about the previous take, and the record light is on.
  void _flushUploadError(String message) {
    if (!ref.mounted) return;
    if (state.isRecording) {
      _pendingUploadError = message;
      return;
    }
    _emitEvent(KaraokeNotice(message, title: 'Upload Failed'));
  }

  void _resetUpload() {
    _hasUploaded = false;
    _lastUploadError = null;
    if (ref.mounted) state = state.copyWith(uploadPhase: UploadPhase.idle, uploadMessage: '');
  }
}

class _UploadFailure implements Exception {
  const _UploadFailure(this.message);

  final String message;
}
