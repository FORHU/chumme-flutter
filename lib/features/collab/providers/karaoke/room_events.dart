part of '../karaoke_controller.dart';

/// The room's socket events: joining, presence, the queue, singer requests,
/// and the countdown and takes the host runs for everyone. RN
/// `useLyricsStudioEvents` and `useLyricsSessionEffects`.
mixin _RoomEvents on _KaraokeBase, _Playback, _Uploads, _Microphone, _Takes, _Recording {
  bool _initialQueueSent = false;
  bool _isClosingStudio = false;

  /// A cancelled singer request the host may still approve: the server only
  /// learns of the cancel if it is quick enough.
  bool _cancelledSingerRequest = false;

  Future<void> _attachSocket() async {
    if (!args.hasStudio) return;
    final RoomSocket socket;
    try {
      // Not waiting for the handshake: register first, join on `connect`.
      socket = await ref.read(ensureRoomSocketProvider)();
    } on Object catch (e, st) {
      Log.error('[Karaoke] Could not get the socket', e, st);
      return;
    }
    if (!ref.mounted) return;
    _socket = socket;

    _handlers = {
      StudioEvents.connect: _onConnect,
      StudioEvents.disconnect: _onDisconnect,
      StudioEvents.joinStudioSuccess: _onJoinSuccess,
      StudioEvents.studioPresenceUpdate: _onPresence,
      StudioEvents.queueUpdated: _onQueueUpdated,
      StudioEvents.songChanged: _onSongChanged,
      StudioEvents.singerRequest: _onSingerRequest,
      StudioEvents.singerApproved: _onSingerApproved,
      StudioEvents.singerRejected: _onSingerRejected,
      StudioEvents.singerRequestCancelled: _onSingerRequestCancelled,
      StudioEvents.countdownStarted: _onCountdownStarted,
      StudioEvents.countdownCancelled: _onCountdownCancelled,
      StudioEvents.takesDiscarded: _onTakesDiscarded,
      StudioEvents.takeDeleted: _onTakeDeleted,
      StudioEvents.trackSeeked: _onTrackSeeked,
      StudioEvents.recordingStarted: _onRecordingStarted,
      StudioEvents.recordingStopped: _onRecordingStopped,
      StudioEvents.recordingSaved: _onRecordingSaved,
      StudioEvents.studioClosed: _onStudioClosed,
      for (final event in StudioEvents.errors) event: _onStudioError,
    };
    _handlers.forEach(socket.on);

    state = state.copyWith(connected: socket.connected, hasConnected: socket.connected);
    if (socket.connected) _join();
  }

  /// Joins the studio's room. Sent on every connect, so a reconnect rejoins.
  ///
  /// Only a device that picked the song claims PRODUCER. Otherwise `role` is
  /// left out so the server keeps the membership it has: sending a guessed
  /// LISTENER demoted approved singers on every rejoin.
  void _join() => _emit(StudioEvents.joinStudio, {
    'studioId': args.studioId,
    'keyPassword': ?args.keyPassword,
    if (args.startedHere) 'role': StudioRole.producer.wire,
  });

  void _onConnect(dynamic _) {
    if (!ref.mounted) return;
    state = state.copyWith(connected: true, hasConnected: true);
    _join();
  }

  void _onDisconnect(dynamic _) {
    if (ref.mounted) state = state.copyWith(connected: false);
  }

  void _onJoinSuccess(dynamic data) {
    if (!ref.mounted) return;
    final json = asJson(data);
    final info = asJson(json['data']);
    final me = _userId;
    final users = json['users'] is List
        ? (json['users'] as List).map(StudioUser.fromJson).nonNulls.toList()
        : const <StudioUser>[];
    final queue = QueueItem.listFrom(json['queue']);

    final isOwner = textField(info, 'ownerId') == me;
    final membership = users.where((u) => u.userId == me).firstOrNull?.role;
    // Owners, and whoever opened the room with a song, stay PRODUCER: the join
    // just emitted may not show in this payload yet, and a stale row would
    // demote them mid-session. A joiner trusts the server's membership: they
    // arrive with no song, so pinning them as listeners left their microphone
    // off and nothing of theirs ever reached a recording.
    final role = isOwner || args.startedHere
        ? StudioRole.producer
        : (membership ?? StudioRole.listener);

    var requests = state.singerRequests;
    if (role == StudioRole.producer) {
      // Sent on every join, so a host who reconnects keeps what came meanwhile.
      final pending = json['pendingSingerRequests'];
      requests = [
        if (pending is List)
          for (final r in pending.whereType<Map<String, dynamic>>())
            if (textField(r, 'userId') case final id?)
              SingerRequest(userId: id, userName: textField(r, 'name') ?? 'Someone'),
      ];
    }

    state = state.copyWith(
      role: role,
      hostName: textField(info, 'ownerName'),
      singerRequests: requests,
      queue: queue,
      studioRecording: json['state'] == 'RECORDING',
      participants: state.participants.isEmpty
          ? [
              for (final u in users)
                if (u.isConnected) RoomParticipant(userId: u.userId, name: u.name),
            ]
          : null,
    );

    // The rest of a multi-song pick, now that the room is joined. The server
    // refuses queue_song from a socket that isn't in it, and join_studio_success
    // comes again on every reconnect, hence the flag.
    if (args.hasStudio && args.queueSongIds.isNotEmpty && !_initialQueueSent) {
      _initialQueueSent = true;
      final queued = queue.map((q) => q.musicId).toSet();
      for (final id in args.queueSongIds.where((id) => id.isNotEmpty && !queued.contains(id))) {
        _emit(StudioEvents.queueSong, {'studioId': args.studioId, 'musicId': id});
      }
    }

    final musicId = textField(json, 'musicId');
    if (musicId != null) {
      if (musicId != _resolvedSongId) _setSong(musicId);
      _maybeAutoPlay();
      return;
    }

    if (args.startedHere) {
      // We arrived with the song. Room Overview emits select_song just before
      // this screen joins, and the server can answer the join before playNow
      // has stored it, so a null here is a race, not a missing song. Send it
      // again so the room catches up instead of telling the host to go back.
      _emit(StudioEvents.selectSong, {'studioId': args.studioId, 'musicId': args.songId});
      return;
    }

    if (isOwner) {
      state = state.copyWith(isLoading: false);
      _emitEvent(
        const KaraokePrompt(
          title: 'Select a Song',
          message: 'Please go back and select a song to start your session.',
          confirmText: 'Go Back',
          cancelText: 'Stay Here',
          action: PromptAction.leave,
        ),
      );
    } else if (!users.any((u) => u.isConnected && u.userId != me)) {
      state = state.copyWith(isLoading: false);
      _emitEvent(
        const KaraokePrompt(
          title: 'Room Not Active',
          message: 'This room has no active session. Please join a room that is currently live.',
          confirmText: 'Go Back',
          cancelText: 'Stay Here',
          action: PromptAction.leave,
        ),
      );
    }
  }

  void _onPresence(dynamic data) {
    if (!ref.mounted) return;
    state = state.copyWith(participants: RoomParticipant.listFromPresence(data));
  }

  void _onQueueUpdated(dynamic data) {
    if (!ref.mounted) return;
    state = state.copyWith(queue: QueueItem.listFrom(asJson(data)['queue']));
  }

  void _onSongChanged(dynamic data) {
    if (!ref.mounted) return;
    final musicId = textField(asJson(data), 'musicId');
    if (musicId == null || musicId == _resolvedSongId) return;
    // The takes belonged to the last song, and the screen stays up across the
    // switch.
    _clearTakes();
    _setSong(musicId);
  }

  void _onSingerRequest(dynamic data) {
    // Only the host answers requests.
    if (!ref.mounted || state.role != StudioRole.producer) return;
    final json = asJson(data);
    final id = textField(json, 'userId');
    if (id == null || state.singerRequests.any((r) => r.userId == id)) return;
    final name = textField(asJson(json['user']), 'name') ?? 'Someone';
    state = state.copyWith(
      singerRequests: [
        ...state.singerRequests,
        SingerRequest(userId: id, userName: name),
      ],
    );
  }

  void _onSingerApproved(dynamic data) {
    if (!ref.mounted || textField(asJson(data), 'userId') != _userId) return;
    state = state.copyWith(hasRequestedSinger: false);
    // Cancelled here, but the host still approved it: ask rather than switch
    // roles under the user.
    if (_cancelledSingerRequest) {
      _cancelledSingerRequest = false;
      _emitEvent(
        const KaraokePrompt(
          title: 'You were approved',
          message: 'The host approved your earlier request to sing. Join as a singer?',
          confirmText: 'Join',
          cancelText: 'Not now',
          action: PromptAction.becomeSinger,
        ),
      );
      return;
    }
    state = state.copyWith(role: StudioRole.singer);
    _emitEvent(
      const KaraokeNotice(
        "You're now a singer! You can add songs to the queue.",
        title: 'Approved',
        tone: NoticeTone.success,
      ),
    );
  }

  void _onSingerRejected(dynamic data) {
    if (!ref.mounted || textField(asJson(data), 'userId') != _userId) return;
    state = state.copyWith(hasRequestedSinger: false);
    // Already cancelled here: a denial of it is old news.
    if (_cancelledSingerRequest) {
      _cancelledSingerRequest = false;
      return;
    }
    _emitEvent(
      const KaraokeNotice('Your request to sing was denied by the host.', title: 'Request Denied'),
    );
  }

  void _onSingerRequestCancelled(dynamic data) {
    if (!ref.mounted) return;
    final id = textField(asJson(data), 'userId');
    state = state.copyWith(singerRequests: [...state.singerRequests.where((r) => r.userId != id)]);
  }

  void _onCountdownStarted(dynamic data) {
    // Our own countdown comes back to us too (the room includes the sender).
    if (!ref.mounted || _countdownInitiated) return;
    final seconds = asJson(data)['seconds'];
    _beginCountdown(seconds is num ? seconds.toInt() : 3);
  }

  void _onCountdownCancelled(dynamic _) {
    if (!ref.mounted) return;
    _countdownInitiated = false;
    _listenerCountdown?.cancel();
    state = state.copyWith(isCountingDown: false);
    _emitEvent(const AnnounceEvent('Countdown cancelled'));
  }

  void _onTakesDiscarded(dynamic data) {
    if (!ref.mounted) return;
    // The host discarded the round: everyone's takes are gone server-side.
    if (textField(asJson(data), 'musicId') != effectiveSongId) return;
    _clearTakes();
  }

  void _onTakeDeleted(dynamic data) {
    if (!ref.mounted) return;
    final fileId = textField(asJson(data), 'fileId');
    state = state.copyWith(takes: [...state.takes.where((t) => t.fileId != fileId)]);
  }

  void _onTrackSeeked(dynamic data) {
    if (!ref.mounted) return;
    final json = asJson(data);
    // The host's own seek was applied as they made it.
    if (textField(json, 'seekedBy') == _userId) return;
    final ms = json['positionMs'];
    if (ms is! num) return;
    unawaited(_backing.seek(Duration(milliseconds: ms.toInt())));
    positionMs.value = ms.toInt();
  }

  void _onStudioClosed(dynamic data) {
    if (!ref.mounted || _isClosingStudio) return;
    // Closed by the owner or by cleanup: stop everything and leave. The track
    // stops for everyone, since listeners hear it too and never record.
    unawaited(_stopBacking());
    if (state.isRecording) unawaited(_stopMic());
    unawaited(_preview.pause());
    _emitEvent(StudioClosedEvent(textField(asJson(data), 'message') ?? 'This studio was closed.'));
  }

  void _onRecordingStarted(dynamic data) {
    if (!ref.mounted) return;
    final performers = asJson(data)['performers'];
    state = state.copyWith(
      studioRecording: true,
      performers: [
        if (performers is List)
          for (final p in performers.whereType<Map<String, dynamic>>()) ?textField(p, 'name'),
      ],
    );
    unawaited(_startFromRoom());
  }

  /// Sing along with a take the host started: play the track, and record if
  /// this device is a singer.
  Future<void> _startFromRoom() async {
    try {
      // The host already started its own, and starting twice trips the
      // recorder.
      if (_producerStartedLocally) return;
      _recordingStartedAtMs = 0;
      // Not loaded yet: it starts on its own once it is (`_maybeAutoPlay`).
      if (state.isLoaded) await _play();
      if (!state.role.canRecord) return;
      if (await _startMic()) {
        _recordingStartedAtMs = clock.now().millisecondsSinceEpoch;
      } else {
        await _stopBacking();
        Log.error('[Karaoke] Failed to auto-start recording');
      }
    } on Object catch (e, st) {
      Log.error('[Karaoke] Error auto-starting recording', e, st);
    }
  }

  void _onRecordingStopped(dynamic _) {
    if (!ref.mounted) return;
    state = state.copyWith(studioRecording: false, performers: const []);
    unawaited(_stopFromRoom());
  }

  /// A take the room ended: stop the track, and for a singer save and send
  /// what was recorded.
  Future<void> _stopFromRoom() async {
    try {
      await _stopBacking();
      // Listeners only hear the track. A device that stopped on its own button
      // (the host) has already handled its take, or is mid-way through it.
      if (!state.role.canRecord || !state.isRecording || _stopping) return;
      final path = await _stopMic();
      await _afterTake(path);
    } on Object catch (e, st) {
      Log.error('[Karaoke] Error auto-stopping recording', e, st);
    }
  }

  void _onRecordingSaved(dynamic data) {
    if (!ref.mounted) return;
    if (textField(asJson(data), 'studioId') != args.studioId) return;
    _saveTimer?.cancel();
    _saveTimer = null;
    _resetUpload();
    // The takes are in My Recordings now; clearing them drops the take-ready
    // row so Save can't be pressed twice for the same session.
    _deleteTakeFiles(state.takes);
    state = state.copyWith(isSaving: false, takes: const []);
    _emitEvent(
      const KaraokePrompt(
        title: 'Success',
        message: 'Recording saved successfully!',
        confirmText: 'Go Back',
        cancelText: 'Stay Here',
        action: PromptAction.leave,
      ),
    );
  }

  void _onStudioError(dynamic data) {
    if (!ref.mounted) return;
    final json = asJson(data);
    final message = textField(json, 'message');
    Log.warn('[Karaoke] Studio error: $json');
    if (textField(json, 'code') == 'REQUEST_NOT_PENDING') {
      // The listener cancelled before the host answered.
      _emitEvent(
        const KaraokeNotice(
          'That person cancelled their request to sing.',
          title: 'Request withdrawn',
          tone: NoticeTone.info,
        ),
      );
    } else if (message == 'Invalid studio key') {
      _emitEvent(const InvalidKeyEvent());
    } else if (message == 'Studio has been closed') {
      _emitEvent(
        const KaraokePrompt(
          title: 'Studio Closed',
          message: 'This studio has been closed.',
          confirmText: 'Go Back',
          cancelText: 'Stay Here',
          action: PromptAction.home,
        ),
      );
    }
  }
}
