part of '../karaoke_controller.dart';

/// The takes on this device: previewing, deleting, and the host's Save. RN
/// `useTakeActions`.
mixin _Takes on _KaraokeBase, _Playback, _Uploads {
  Timer? _saveTimer;

  void _deleteTakeFiles(Iterable<Take> takes) {
    for (final take in takes) {
      try {
        File(take.path).deleteSync();
      } on FileSystemException {
        // Already gone.
      }
    }
  }

  /// Drops every local take and the preview, as when the host discards the
  /// round or the song changes.
  void _clearTakes() {
    unawaited(_preview.pause());
    _deleteTakeFiles(state.takes);
    _resetUpload();
    state = state.copyWith(takes: const [], activeTakeId: null);
  }

  /// Host: discards every take, everyone's, for this song.
  void retake() {
    unawaited(_preview.pause());
    _deleteTakeFiles(state.takes);
    _resetUpload();
    state = state.copyWith(takes: const [], activeTakeId: null);
    // Server-side too, or Save would still merge them. `takes_discarded` then
    // resets the singers.
    final musicId = effectiveSongId;
    if (args.hasStudio && musicId != null) {
      _emit(StudioEvents.discardTakes, {'studioId': args.studioId, 'musicId': musicId});
    }
  }

  /// Host: removes the newest take only.
  void deleteLastTake() {
    final latest = state.takes.firstOrNull;
    final musicId = effectiveSongId;
    if (latest == null || latest.fileId == null || !args.hasStudio || musicId == null) return;
    if (state.activeTakeId != null) unawaited(stopPreview());
    _emit(StudioEvents.deleteTake, {
      'studioId': args.studioId,
      'musicId': musicId,
      'fileId': latest.fileId,
    });
    // Optimistic; `take_deleted` confirms it, and covers the other devices.
    _deleteTakeFiles([latest]);
    state = state.copyWith(takes: [...state.takes.where((t) => t.id != latest.id)]);
  }

  /// Plays the newest take, or the merged mix when others are recording too.
  Future<void> preview() async {
    // Mid-take there is nothing to hear yet, and "record something first"
    // with the light on reads as a broken recorder.
    if (state.isRecording) {
      _emitEvent(
        const KaraokeNotice(
          'Stop the current take first, then tap Preview.',
          title: 'Still Recording',
        ),
      );
      return;
    }

    final others = args.hasStudio
        ? state.participants.any((p) => p.userId != _userId && p.isRecording)
        : false;
    if (!others || state.role != StudioRole.producer || !args.hasStudio) {
      final latest = state.takes.firstOrNull;
      if (latest == null) {
        _emitEvent(
          const KaraokeNotice('Record something first, then tap Preview.', title: 'No Recording'),
        );
        return;
      }
      return _playTake(latest.id, latest.path);
    }

    final musicId = effectiveSongId;
    if (musicId == null) return;
    try {
      state = state.copyWith(isPreviewing: true);
      final url = await ref
          .read(studioRepositoryProvider)
          .previewRecording(args.studioId!, musicId);
      if (url == null) {
        _emitEvent(
          const KaraokeNotice('Could not generate merged preview.', title: 'Preview Failed'),
        );
      } else {
        await _playTake('merged_preview', url);
      }
    } on Object catch (e, st) {
      Log.error('[Karaoke] Preview error', e, st);
      _emitEvent(
        KaraokeNotice(
          e is ApiException ? e.message : 'Failed to generate preview.',
          title: 'Preview Error',
        ),
      );
    } finally {
      if (ref.mounted) state = state.copyWith(isPreviewing: false);
    }
  }

  Future<void> _playTake(String id, String source) async {
    try {
      await _preview.pause();
      if (state.isPlaying) await _stopBacking();
      final isRemote = source.startsWith('http://') || source.startsWith('https://');
      await _preview.load(isRemote ? source : Uri.file(source).toString());
      await _preview.play();
      if (ref.mounted) state = state.copyWith(activeTakeId: id);
    } on Object catch (e, st) {
      Log.error('[Karaoke] Error playing recording', e, st);
      _emitEvent(const KaraokeNotice('Failed to play recording'));
    }
  }

  Future<void> stopPreview() async {
    try {
      await _preview.pause();
    } on Object catch (e) {
      Log.warn('[Karaoke] Could not stop the preview: $e');
    }
    if (ref.mounted) state = state.copyWith(activeTakeId: null);
  }

  /// Re-sends the newest take after a failed upload. The file is still on the
  /// device, so the singer needn't sing again.
  Future<void> retryUpload() async {
    final latest = state.takes.firstOrNull;
    final songId = effectiveSongId;
    if (latest == null || !args.hasStudio || songId == null) {
      _flushUploadError('There is no take to resend. Please record again.');
      return;
    }
    await _uploadTake(latest, songId);
  }

  /// Host: asks the server to merge everyone's takes into one recording. The
  /// result arrives as `recording_saved`.
  Future<void> save() async {
    if (state.isSaving) return;
    final song = state.song;
    if (song == null) {
      _emitEvent(const KaraokeNotice('Song information is missing.'));
      return;
    }
    if (!args.hasStudio) {
      // Merging and publishing happen on the server, so a take recorded
      // outside a room has nowhere to go.
      _emitEvent(
        const KaraokeNotice(
          'Recordings are merged and published by the studio. Start or join a collaboration room, then record to save takes to My Recordings.',
          title: 'No Room to Publish To',
        ),
      );
      return;
    }
    // A take in progress isn't in the list until it stops; "no recordings" with
    // the light on would read as it having failed.
    if (state.isRecording) {
      _emitEvent(
        const KaraokeNotice('Stop the current take first, then save.', title: 'Still Recording'),
      );
      return;
    }
    if (state.takes.isEmpty) {
      _emitEvent(
        const KaraokeNotice(
          'Please record at least one take before saving.',
          title: 'No Recordings',
        ),
      );
      return;
    }
    if (state.uploadPhase == UploadPhase.uploading) {
      _emitEvent(
        const KaraokeNotice(
          'Please wait for your voice recording to finish uploading.',
          title: 'Upload In Progress',
        ),
      );
      return;
    }
    if (state.uploadPhase == UploadPhase.error) {
      _emitEvent(
        const KaraokeNotice(
          'Your voice recording failed to upload. Please try recording again before saving.',
          title: 'Upload Failed',
        ),
      );
      return;
    }
    // A take on the device isn't one on the server: Save pressed before the
    // upload landed would 400 with "No audio chunks found".
    if (!_hasUploaded) {
      _emitEvent(
        const KaraokeNotice(
          'Your take has not finished reaching the studio. Wait a moment and try again, or record the take once more.',
          title: 'Take Not Uploaded Yet',
        ),
      );
      return;
    }

    // The id the chunks were filed under.
    final musicId = effectiveSongId ?? song.id;
    try {
      state = state.copyWith(isSaving: true);
      final job = await ref
          .read(studioRepositoryProvider)
          .saveRecording(args.studioId!, musicId, duration: state.recordingSeconds);
      if (!ref.mounted) return;

      // Zero means every audio_chunk was lost: the merge would produce nothing,
      // so fail now rather than after the timeout. A server that leaves the
      // count out falls through to the normal wait.
      if (job.chunkCount == 0) {
        state = state.copyWith(isSaving: false);
        _emitEvent(
          const KaraokeNotice(
            'The studio did not receive any of your takes, so there is nothing to merge. Check your connection and record again.',
            title: 'Nothing to Save',
          ),
        );
        return;
      }

      // Saving stays on until `recording_saved`, or this gives up.
      _saveTimer?.cancel();
      _saveTimer = Timer(saveTimeout, () {
        if (!ref.mounted) return;
        Log.warn('[Karaoke] Save timed out waiting for the socket event');
        state = state.copyWith(isSaving: false);
        _emitEvent(
          const KaraokeNotice(
            'The recording may still be processing. Check your recordings later.',
            title: 'Save Timeout',
          ),
        );
      });
    } on Object catch (e) {
      // The takes stay: clearing them on one transient error would mean
      // singing the whole song again.
      if (!ref.mounted) return;
      state = state.copyWith(isSaving: false);
      _emitEvent(KaraokeNotice(e is ApiException ? e.message : 'Failed to save recording'));
    }
  }
}
