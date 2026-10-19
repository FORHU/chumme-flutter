import 'dart:async';

import 'package:chumme/core/files/file_upload_repository.dart';
import 'package:chumme/features/collab/data/lyrics_models.dart';
import 'package:chumme/features/collab/data/studio_repository.dart';
import 'package:chumme/features/collab/providers/karaoke_controller.dart';
import 'package:chumme/features/collab/providers/karaoke_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../community/fake_room_socket.dart';
import '../community/fake_voice_recorder.dart';
import 'fakes.dart';
import 'karaoke_harness.dart';

/// Rooms opened by the running test, closed when it ends. A take left running
/// holds timers, and the binding fails a test that ends with any pending.
final _rooms = <_Room>[];

/// [testWidgets] (fake time, which the take’s timers and clock need) that
/// closes every room it opened.
void controllerTest(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    _rooms.clear();
    try {
      await body(tester);
    } finally {
      for (final room in _rooms) {
        room.close();
      }
      _rooms.clear();
      await tester.pump();
    }
  });
}

/// A room with the controller under test in it.
class _Room {
  _Room(this.args, {int takeBytes = 5000}) : fakes = KaraokeFakes(takeBytes: takeBytes) {
    container = ProviderContainer(overrides: fakes.overrides);
    container.listen(karaokeControllerProvider(args), (_, _) {});
    controller.events.listen(events.add);
    _rooms.add(this);
  }

  bool _closed = false;

  /// Leaves the screen: disposes the controller and with it every timer.
  void close() {
    if (_closed) return;
    _closed = true;
    container.dispose();
  }

  final KaraokeArgs args;
  final KaraokeFakes fakes;
  FakeRoomSocket get socket => fakes.socket;
  FakeAudioEngine get backing => fakes.backing;
  FakeAudioEngine get preview => fakes.preview;
  FakeVoiceRecorder get recorder => fakes.recorder;
  FakeFileUploadRepository get uploads => fakes.uploads;
  FakeKaraokeStudioRepository get studio => fakes.studio;
  FakeKaraokeMusicRepository get music => fakes.music;
  late final ProviderContainer container;
  final events = <KaraokeEvent>[];

  KaraokeController get controller => container.read(karaokeControllerProvider(args).notifier);
  KaraokeState get state => container.read(karaokeControllerProvider(args));

  List<Object?> emittedData(String event) => [
    for (final (name, data) in socket.emitted)
      if (name == event) data,
  ];

  List<String> get noticeMessages => [for (final e in events.whereType<KaraokeNotice>()) e.message];

  /// The server's answer to our join.
  void joined({
    String owner = 'me',
    String? musicId,
    String? roomState,
    List<Map<String, Object?>> users = const [],
    List<Map<String, Object?>> queue = const [],
    List<Map<String, Object?>> pending = const [],
    String? ownerName,
  }) => socket.fire('join_studio_success', {
    'studioId': args.studioId,
    'data': {'ownerId': owner, 'ownerName': ?ownerName},
    'users': users,
    'state': roomState ?? 'IDLE',
    'queue': queue,
    'pendingSingerRequests': pending,
    'musicId': ?musicId,
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
  }
}

void main() {
  const hostArgs = KaraokeArgs(studioId: 'room-1', songId: 'm1', keyPassword: 'ABC123');
  const guestArgs = KaraokeArgs(studioId: 'room-1');

  /// The host with the song loaded and the room joined.
  Future<_Room> hostRoom(WidgetTester tester, {int takeBytes = 5000, KaraokeArgs? args}) async {
    final room = _Room(args ?? hostArgs, takeBytes: takeBytes);
    await room.settle(tester);
    room.joined(musicId: 'm1');
    await room.settle(tester);
    return room;
  }

  group('joining', () {
    controllerTest('the host joins as PRODUCER with the key, and loads the song they picked', (
      tester,
    ) async {
      final room = _Room(hostArgs);
      await room.settle(tester);

      expect(room.emittedData('join_studio'), [
        {'studioId': 'room-1', 'keyPassword': 'ABC123', 'role': 'PRODUCER'},
      ]);
      expect(room.music.loaded, ['m1']);
      expect(room.backing.log, contains('load https://cdn.test/m1.mp3'));
      expect(room.state.isLoading, isFalse);
      expect(room.state.isLoaded, isTrue);
      expect(room.state.song?.title, 'Song m1');
      expect(room.state.role, StudioRole.producer);
      expect(room.state.duration, const Duration(seconds: 200));
    });

    controllerTest('a joiner leaves the role out, so the server keeps theirs', (tester) async {
      final room = _Room(guestArgs);
      await room.settle(tester);

      expect(room.emittedData('join_studio'), [
        {'studioId': 'room-1'},
      ]);
      // Nothing to show until the room says what's playing.
      expect(room.state.isLoading, isTrue);
      expect(room.music.loaded, isEmpty);
      expect(room.state.role, StudioRole.listener);
    });

    controllerTest('a joiner loads the room’s song and takes the role the server has for them', (
      tester,
    ) async {
      final room = _Room(guestArgs);
      await room.settle(tester);

      room.joined(
        owner: 'someone-else',
        musicId: 'm7',
        ownerName: 'Host Hana',
        users: [
          {'userId': 'me', 'name': 'Mina', 'role': 'SINGER', 'isConnected': true},
          {'userId': 'someone-else', 'name': 'Hana', 'role': 'PRODUCER', 'isConnected': true},
        ],
      );
      await room.settle(tester);

      expect(room.music.loaded, ['m7']);
      expect(room.state.role, StudioRole.singer);
      expect(room.state.hostName, 'Host Hana');
      expect(room.state.isLoaded, isTrue);
    });

    controllerTest('a joiner the server doesn’t know is a listener', (tester) async {
      final room = _Room(guestArgs);
      await room.settle(tester);
      room.joined(owner: 'x', musicId: 'm7');
      await room.settle(tester);
      expect(room.state.role, StudioRole.listener);
    });

    controllerTest('the owner coming back without a song is told to pick one', (tester) async {
      final room = _Room(guestArgs);
      await room.settle(tester);

      room.joined(owner: 'me');
      await room.settle(tester);

      expect(room.state.role, StudioRole.producer);
      expect(room.state.isLoading, isFalse);
      final prompt = room.events.whereType<KaraokePrompt>().single;
      expect(prompt.title, 'Select a Song');
      expect(prompt.action, PromptAction.leave);
    });

    controllerTest('a room with no song and nobody else in it is not active', (tester) async {
      final room = _Room(guestArgs);
      await room.settle(tester);

      room.joined(
        owner: 'x',
        users: [
          {'userId': 'me', 'name': 'Mina', 'role': 'LISTENER', 'isConnected': true},
        ],
      );
      await room.settle(tester);

      expect(room.events.whereType<KaraokePrompt>().single.title, 'Room Not Active');
    });

    controllerTest('a room with no song but someone connected waits for the host to pick', (
      tester,
    ) async {
      final room = _Room(guestArgs);
      await room.settle(tester);

      room.joined(
        owner: 'x',
        users: [
          {'userId': 'x', 'name': 'Hana', 'role': 'PRODUCER', 'isConnected': true},
        ],
      );
      await room.settle(tester);
      expect(room.events.whereType<KaraokePrompt>(), isEmpty);
      expect(room.state.isLoading, isTrue);

      // The host picks.
      room.socket.fire('song_changed', {'musicId': 'm3'});
      await room.settle(tester);
      expect(room.music.loaded, ['m3']);
      expect(room.state.song?.id, 'm3');
    });

    controllerTest('songs picked after the first are queued once, and not again on a rejoin', (
      tester,
    ) async {
      final room = _Room(
        const KaraokeArgs(studioId: 'room-1', songId: 'm1', queueSongIds: ['m2', 'm3', 'm4']),
      );
      await room.settle(tester);

      room.joined(
        musicId: 'm1',
        queue: [
          {'musicId': 'm3', 'title': 'Three', 'artist': 'A', 'queuedByName': 'Mina'},
        ],
      );
      await room.settle(tester);
      expect(room.emittedData('queue_song'), [
        {'studioId': 'room-1', 'musicId': 'm2'},
        {'studioId': 'room-1', 'musicId': 'm4'},
      ], reason: 'm3 is already queued');

      room.joined(musicId: 'm1');
      await room.settle(tester);
      expect(room.emittedData('queue_song'), hasLength(2));
    });

    controllerTest('joins on every connect, so a reconnect rejoins', (tester) async {
      final room = _Room(hostArgs);
      await room.settle(tester);
      expect(room.state.connected, isTrue);

      room.socket.serverDisconnect();
      expect(room.state.connected, isFalse);
      expect(room.state.hasConnected, isTrue);

      room.socket.serverConnect();
      expect(room.state.connected, isTrue);
      expect(room.emittedData('join_studio'), hasLength(2));
    });

    controllerTest('a song that cannot be loaded says why, and Retry tries again', (tester) async {
      final room = _Room(hostArgs);
      room.music.onSong = (_) async => throw const KaraokeLoadException('Song not found');
      await room.settle(tester);

      expect(room.state.error, 'Song not found');
      expect(room.state.isLoading, isFalse);

      room.music.onSong = (id) async => song(id);
      await room.controller.retryLoad();
      await room.settle(tester);
      expect(room.state.error, isNull);
      expect(room.state.song?.id, 'm1');
    });

    controllerTest('solo practice needs a song, and does not touch the socket', (tester) async {
      final none = _Room(const KaraokeArgs());
      await none.settle(tester);
      expect(none.state.error, 'No song selected. Please go back and select a song.');

      final solo = _Room(const KaraokeArgs(songId: 'm1'));
      await solo.settle(tester);
      expect(solo.state.isLoaded, isTrue);
      expect(solo.socket.emitted, isEmpty);
      expect(solo.state.connected, isTrue);
    });
  });

  group('the room', () {
    controllerTest('presence updates the participants; a join seeds them', (tester) async {
      final room = _Room(guestArgs);
      await room.settle(tester);
      room.joined(
        owner: 'x',
        musicId: 'm1',
        users: [
          {'userId': 'x', 'name': 'Hana', 'role': 'PRODUCER', 'isConnected': true},
          {'userId': 'gone', 'name': 'Away', 'role': 'LISTENER', 'isConnected': false},
        ],
      );
      await room.settle(tester);
      expect(room.state.participants.map((p) => p.name), ['Hana']);

      room.socket.fire('studio_presence_update', {
        'allUsers': [
          {'userId': 'x', 'name': 'Hana'},
          {'userId': 'me', 'name': 'Mina'},
        ],
      });
      expect(room.state.participants.map((p) => p.name), ['Hana', 'Mina']);
    });

    controllerTest('the queue follows queue_updated', (tester) async {
      final room = await hostRoom(tester);
      room.socket.fire('queue_updated', {
        'queue': [
          {'musicId': 'm2', 'title': 'Two', 'artist': 'A', 'cover': null, 'queuedByName': 'Hana'},
        ],
      });
      expect(room.state.queue.single.title, 'Two');
      expect(room.state.queue.single.queuedByName, 'Hana');
    });

    controllerTest('queue actions go to the room', (tester) async {
      final room = await hostRoom(tester);
      room.controller
        ..queueSong('m9')
        ..removeQueued(2)
        ..playNext();

      expect(room.emittedData('queue_song'), [
        {'studioId': 'room-1', 'musicId': 'm9'},
      ]);
      expect(room.emittedData('remove_queued_song'), [
        {'studioId': 'room-1', 'index': 2},
      ]);
      expect(room.emittedData('play_next_song'), [
        {'studioId': 'room-1'},
      ]);
    });

    controllerTest('a new song replaces the old one and drops its takes', (tester) async {
      final room = await hostRoom(tester);
      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      final stop = room.controller.toggleRecord();
      await tester.pump(const Duration(seconds: 1));
      await stop;
      expect(room.state.takes, hasLength(1));

      room.socket.fire('song_changed', {'musicId': 'm2'});
      await room.settle(tester);

      expect(room.state.song?.id, 'm2');
      expect(room.state.takes, isEmpty);
      expect(room.preview.log, contains('pause'));
    });

    controllerTest('the host’s lyric line is broadcast, only while playing', (tester) async {
      final room = await hostRoom(tester);
      room.controller.onLineChange(1);
      expect(room.emittedData('sync_lyrics'), isEmpty, reason: 'not playing yet');

      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      room.controller.onLineChange(1);
      expect(room.emittedData('sync_lyrics'), [
        {'studioId': 'room-1', 'lineIndex': 1},
      ]);

      // Guests don't broadcast.
      final guest = _Room(guestArgs);
      await guest.settle(tester);
      guest.controller.onLineChange(1);
      expect(guest.emittedData('sync_lyrics'), isEmpty);
    });

    controllerTest('leaving tells the room and stops the take', (tester) async {
      final room = await hostRoom(tester);
      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      expect(room.state.isRecording, isTrue);

      room.close();
      await tester.pump();
      expect(room.emittedData('leave_studio'), [
        {'studioId': 'room-1'},
      ]);
      expect(room.recorder.log, contains('cancel'));
      expect(room.recorder.disposed, isTrue);
    });

    controllerTest('the host closing the room tells everyone, twice over, as RN does', (
      tester,
    ) async {
      final room = await hostRoom(tester);
      await room.controller.closeStudio();
      expect(room.emittedData('close_studio'), [
        {'studioId': 'room-1'},
      ]);
      expect(room.studio.calls, contains('close room-1'));

      // Its own `studio_closed` echo isn't news.
      room.socket.fire('studio_closed', {'message': 'closed'});
      await room.settle(tester);
      expect(room.events.whereType<StudioClosedEvent>(), isEmpty);
    });

    controllerTest('a room closed under us stops everything and says so', (tester) async {
      final room = await hostRoom(tester);
      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();

      room.socket.fire('studio_closed', {'studioId': 'room-1', 'message': 'Owner left'});
      await tester.pump(const Duration(seconds: 1));
      await room.settle(tester);

      expect(room.events.whereType<StudioClosedEvent>().single.message, 'Owner left');
      expect(room.backing.log, contains('pause'));
      expect(room.recorder.log, contains('stop'));
      expect(room.preview.log, contains('pause'));
    });
  });

  group('a take, as the host', () {
    controllerTest('the record button counts down in the room, then starts mic, track, server', (
      tester,
    ) async {
      final room = await hostRoom(tester);

      await room.controller.toggleRecord();
      expect(room.state.isCountingDown, isTrue);
      expect(room.state.countdownSeconds, 3);
      expect(room.emittedData('recording_countdown'), [
        {'studioId': 'room-1', 'seconds': 3},
      ]);
      // Nothing yet: it waits for GO!
      expect(room.recorder.log, isEmpty);

      // The echo of our own countdown doesn't restart it.
      room.socket.fire('countdown_started', {'seconds': 3});
      expect(room.state.countdownSeconds, 3);

      await room.controller.onCountdownComplete();
      expect(room.state.isCountingDown, isFalse);
      expect(room.recorder.log, ['start'], reason: 'mic before the track');
      expect(room.backing.log.last, 'play');
      expect(room.state.isRecording, isTrue);
      expect(room.state.isPlaying, isTrue);
      expect(room.studio.calls, ['start-recording room-1 m1']);
    });

    controllerTest('the echo of our own recording_started does not start things twice', (
      tester,
    ) async {
      final room = await hostRoom(tester);
      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();

      room.socket.fire('recording_started', {
        'performers': [
          {'userId': 'me', 'name': 'Mina'},
        ],
      });
      await room.settle(tester);

      expect(room.recorder.log, ['start']);
      expect(room.backing.log.where((l) => l == 'play'), hasLength(1));
      expect(room.state.performers, ['Mina']);
    });

    controllerTest('a mic that will not start aborts the take and says why', (tester) async {
      final room = await hostRoom(tester);
      room.recorder.allowed = false;

      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      await room.settle(tester);

      expect(room.state.isRecording, isFalse);
      expect(room.state.isPlaying, isFalse, reason: 'the track must not play for a dead mic');
      expect(room.studio.calls, isEmpty, reason: 'and the room is not told a take began');
      final notice = room.events.whereType<KaraokeNotice>().single;
      expect(notice.title, 'Recording Did Not Start');
    });

    controllerTest('cancelling the countdown tells the room', (tester) async {
      final room = await hostRoom(tester);
      await room.controller.toggleRecord();
      room.controller.cancelCountdown();

      expect(room.state.isCountingDown, isFalse);
      expect(room.emittedData('cancel_countdown'), [
        {'studioId': 'room-1'},
      ]);
    });

    controllerTest('a countdown cancelled from elsewhere stops ours', (tester) async {
      final room = await hostRoom(tester);
      await room.controller.toggleRecord();
      room.socket.fire('countdown_cancelled', {'studioId': 'room-1'});
      await room.settle(tester);

      expect(room.state.isCountingDown, isFalse);
      expect(room.events.whereType<AnnounceEvent>().last.message, 'Countdown cancelled');
    });

    controllerTest('pressing record before the track has loaded is refused', (tester) async {
      final room = _Room(hostArgs);
      final gate = Completer<Duration?>();
      room.backing.loads = (_) => gate.future;
      await room.settle(tester);

      await room.controller.toggleRecord();
      expect(room.state.isCountingDown, isFalse);
      expect(room.noticeMessages, ['Track not loaded yet. Please wait.']);
      gate.complete(const Duration(seconds: 200));
    });

    controllerTest('stopping keeps the take, uploads it, and files it under the song', (
      tester,
    ) async {
      final room = await hostRoom(tester);
      room.recorder.file = '/tmp/take-1.m4a';
      room.socket.ackReplies['audio_chunk'] = (_) => <String, Object?>{};

      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      await tester.pump(const Duration(seconds: 3));

      final stop = room.controller.toggleRecord();
      await tester.pump(const Duration(milliseconds: 100));
      await stop;
      await room.settle(tester);

      expect(room.recorder.log, ['start', 'stop']);
      expect(room.state.isRecording, isFalse);
      expect(room.state.isPlaying, isFalse);
      expect(room.backing.log, containsAllInOrder(['play', 'pause', 'seek 0']));
      expect(room.studio.calls, contains('stop-recording room-1'));

      final take = room.state.takes.single;
      expect(take.path, '/tmp/take-1.m4a');
      expect(take.seconds, 3);
      expect(take.uploaded, isTrue);
      expect(take.fileId, 'file-1');
      expect(room.state.uploadPhase, UploadPhase.complete);

      // The music library, where the studio looks the id up; not /files.
      expect(room.uploads.uploads.single.category, 'music');
      expect(room.uploads.musicPrefixes.single, 'm1');
      expect(room.uploads.uploads.single.contentType, 'audio/mp4');
      final chunk = room.emittedData('audio_chunk').single! as Map;
      expect(chunk['studioId'], 'room-1');
      expect(chunk['musicId'], 'm1');
      expect(chunk['userId'], 'me');
      expect(chunk['chunk'], {'fileId': 'file-1'});
    });

    controllerTest('a take that is only silence is not uploaded', (tester) async {
      final room = await hostRoom(tester, takeBytes: 100);

      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      final stop = room.controller.toggleRecord();
      await tester.pump(const Duration(seconds: 1));
      await stop;
      await room.settle(tester);

      expect(room.uploads.uploads, isEmpty);
      expect(room.state.uploadPhase, UploadPhase.error);
      expect(room.state.takes.single.uploaded, isFalse);
      expect(
        room.events.whereType<KaraokeNotice>().last.message,
        'Nothing was recorded — check your microphone permission and try again.',
      );
    });

    controllerTest('a recorder with nothing to give back says no audio was captured', (
      tester,
    ) async {
      final room = await hostRoom(tester);
      room.recorder.file = null;

      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      final stop = room.controller.toggleRecord();
      await tester.pump(const Duration(seconds: 1));
      await stop;
      await room.settle(tester);

      expect(room.state.takes, isEmpty);
      expect(
        room.events.whereType<KaraokeNotice>().last.message,
        startsWith('No audio was captured for that take'),
      );
    });

    controllerTest('a rejected chunk is an upload failure, not a quiet success', (tester) async {
      final room = await hostRoom(tester);
      room.socket.ackReplies['audio_chunk'] = (_) => {'error': 'Studio not found'};

      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      final stop = room.controller.toggleRecord();
      await tester.pump(const Duration(seconds: 1));
      await stop;
      await room.settle(tester);

      expect(room.state.uploadPhase, UploadPhase.error);
      expect(room.state.takes.single.uploaded, isFalse);
      final notice = room.events.whereType<KaraokeNotice>().last;
      expect(notice.title, 'Upload Failed');
      expect(notice.message, 'Studio not found');
    });

    controllerTest('a server that never answers fails after 15 seconds', (tester) async {
      final room = await hostRoom(tester);
      room.socket.ackReplies.clear();

      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      final stop = room.controller.toggleRecord();
      await tester.pump(const Duration(seconds: 1));
      await stop;
      await tester.pump(const Duration(seconds: 14));
      expect(room.state.uploadPhase, UploadPhase.uploading);

      await tester.pump(const Duration(seconds: 2));
      expect(room.state.uploadPhase, UploadPhase.error);
      expect(
        room.noticeMessages.last,
        'The server never confirmed your take. Check your connection and record again.',
      );
    });

    controllerTest('an upload that fails while the next take runs is reported after it', (
      tester,
    ) async {
      final room = await hostRoom(tester);
      final gate = Completer<UploadedFile>();
      room.uploads.answer = () => gate.future;

      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      var stop = room.controller.toggleRecord();
      await tester.pump(const Duration(seconds: 1));
      await stop;

      // Next take begins while the first is still uploading.
      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      gate.completeError(Exception('boom'));
      await room.settle(tester);
      expect(room.events.whereType<KaraokeNotice>(), isEmpty, reason: 'held back mid-take');

      room.uploads.answer = () async => const UploadedFile(id: 'f2', fileUrl: 'x');
      stop = room.controller.toggleRecord();
      await tester.pump(const Duration(seconds: 1));
      await stop;
      await room.settle(tester);
      expect(room.events.whereType<KaraokeNotice>().first.title, 'Upload Failed');
    });

    controllerTest('Retry sends the newest take again', (tester) async {
      final room = await hostRoom(tester);
      room.socket.ackReplies['audio_chunk'] = (_) => {'error': 'nope'};

      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      final stop = room.controller.toggleRecord();
      await tester.pump(const Duration(seconds: 1));
      await stop;
      await room.settle(tester);
      expect(room.state.uploadPhase, UploadPhase.error);

      room.socket.ackReplies['audio_chunk'] = (_) => <String, Object?>{};
      await room.controller.retryUpload();
      await room.settle(tester);

      expect(room.uploads.uploads, hasLength(2));
      expect(room.state.uploadPhase, UploadPhase.complete);
      expect(room.state.takes.single.uploaded, isTrue);
    });

    controllerTest('without a connection a take cannot be registered', (tester) async {
      final room = await hostRoom(tester);
      room.socket.connected = false;

      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      final stop = room.controller.toggleRecord();
      await tester.pump(const Duration(seconds: 1));
      await stop;
      await room.settle(tester);

      expect(room.state.uploadPhase, UploadPhase.error);
      expect(room.noticeMessages.last, startsWith('Lost connection to the studio'));
    });
  });

  group('after a take', () {
    /// One take recorded and acked.
    Future<_Room> withTake(WidgetTester tester) async {
      final room = await hostRoom(tester);
      room.recorder.file = '/tmp/take-1.m4a';
      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      await tester.pump(const Duration(seconds: 4));
      final stop = room.controller.toggleRecord();
      await tester.pump(const Duration(milliseconds: 50));
      await stop;
      await room.settle(tester);
      return room;
    }

    controllerTest('Save asks the server to merge, then waits for recording_saved', (tester) async {
      final room = await withTake(tester);
      expect(room.state.mode, ControlsMode.takeReady);

      await room.controller.save();
      expect(room.studio.calls.last, 'save-recording room-1 m1 4');
      expect(room.state.isSaving, isTrue);

      room.socket.fire('recording_saved', {'studioId': 'room-1', 'recordId': 'r1'});
      await room.settle(tester);

      expect(room.state.isSaving, isFalse);
      expect(room.state.takes, isEmpty, reason: 'so Save can’t be pressed twice');
      expect(room.state.uploadPhase, UploadPhase.idle);
      final prompt = room.events.whereType<KaraokePrompt>().single;
      expect(prompt.title, 'Success');
      expect(prompt.action, PromptAction.leave);
    });

    controllerTest('another room’s recording_saved is not ours', (tester) async {
      final room = await withTake(tester);
      await room.controller.save();
      room.socket.fire('recording_saved', {'studioId': 'other-room'});
      await room.settle(tester);
      expect(room.state.isSaving, isTrue);

      room.socket.fire('recording_saved', {'studioId': 'room-1'});
    });

    controllerTest('Save gives up after 30 seconds, keeping the takes', (tester) async {
      final room = await withTake(tester);
      await room.controller.save();

      await tester.pump(const Duration(seconds: 29));
      expect(room.state.isSaving, isTrue);
      await tester.pump(const Duration(seconds: 2));

      expect(room.state.isSaving, isFalse);
      expect(room.state.takes, hasLength(1));
      expect(room.events.whereType<KaraokeNotice>().last.title, 'Save Timeout');
    });

    controllerTest('a save the server refuses keeps the takes for another go', (tester) async {
      final room = await withTake(tester);
      room.studio.saveFailure = Exception('merge queue down');

      await room.controller.save();
      await room.settle(tester);
      expect(room.state.isSaving, isFalse);
      expect(room.state.takes, hasLength(1));
      expect(room.events.whereType<KaraokeNotice>(), isNotEmpty);
    });

    controllerTest('a server that holds no takes is reported straight away', (tester) async {
      final room = await withTake(tester);
      room.studio.chunkCount = 0;

      await room.controller.save();
      await room.settle(tester);
      expect(room.state.isSaving, isFalse);
      expect(room.events.whereType<KaraokeNotice>().last.title, 'Nothing to Save');
    });

    controllerTest('Save says what is missing instead of failing later', (tester) async {
      final room = await hostRoom(tester);
      await room.controller.save();
      expect(room.events.whereType<KaraokeNotice>().last.title, 'No Recordings');

      // A take on the device that the server hasn't acked.
      room.socket.ackReplies.clear();
      room.recorder.file = 'x.m4a';
      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      var stop = room.controller.toggleRecord();
      await tester.pump(const Duration(seconds: 1));
      await stop;
      await room.controller.save();
      expect(room.events.whereType<KaraokeNotice>().last.title, 'Upload In Progress');

      await tester.pump(const Duration(seconds: 16));
      await room.controller.save();
      expect(room.events.whereType<KaraokeNotice>().last.title, 'Upload Failed');
      expect(room.studio.calls.where((c) => c.startsWith('save')), isEmpty);

      // And mid-take, Save asks to stop first.
      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      await room.controller.save();
      expect(room.events.whereType<KaraokeNotice>().last.title, 'Still Recording');
      stop = room.controller.toggleRecord();
      await tester.pump(const Duration(seconds: 1));
      await stop;
      await tester.pump(const Duration(seconds: 16));
    });

    controllerTest('Retake discards locally and for the whole room', (tester) async {
      final room = await withTake(tester);
      room.controller.retake();

      expect(room.state.takes, isEmpty);
      expect(room.state.uploadPhase, UploadPhase.idle);
      expect(room.emittedData('discard_takes'), [
        {'studioId': 'room-1', 'musicId': 'm1'},
      ]);
    });

    controllerTest('the host discarding clears a singer’s takes and sent state too', (
      tester,
    ) async {
      final room = await withTake(tester);
      room.socket.fire('takes_discarded', {'studioId': 'room-1', 'musicId': 'm1'});
      expect(room.state.takes, isEmpty);
      expect(room.state.uploadPhase, UploadPhase.idle);
    });

    controllerTest('a discard for another song is ignored', (tester) async {
      final room = await withTake(tester);
      room.socket.fire('takes_discarded', {'studioId': 'room-1', 'musicId': 'other'});
      expect(room.state.takes, hasLength(1));
    });

    controllerTest('Delete last take removes it here and on the server, by file id', (
      tester,
    ) async {
      final room = await withTake(tester);
      room.controller.deleteLastTake();

      expect(room.emittedData('delete_take'), [
        {'studioId': 'room-1', 'musicId': 'm1', 'fileId': 'file-1'},
      ]);
      expect(room.state.takes, isEmpty);
    });

    controllerTest('take_deleted removes the take with that file id', (tester) async {
      final room = await withTake(tester);
      room.socket.fire('take_deleted', {'fileId': 'someone-else'});
      expect(room.state.takes, hasLength(1));
      room.socket.fire('take_deleted', {'fileId': 'file-1'});
      expect(room.state.takes, isEmpty);
    });

    controllerTest('Preview plays the newest take, and Stop ends it', (tester) async {
      final room = await withTake(tester);

      await room.controller.preview();
      expect(room.preview.log.last, 'play');
      expect(room.preview.log, contains('load file:///tmp/take-1.m4a'));
      expect(room.state.activeTakeId, room.state.takes.first.id);

      await room.controller.stopPreview();
      expect(room.state.activeTakeId, isNull);
    });

    controllerTest('a preview that plays to the end clears itself', (tester) async {
      final room = await withTake(tester);
      await room.controller.preview();
      room.preview.finish();
      await room.settle(tester);
      expect(room.state.activeTakeId, isNull);
    });

    controllerTest('Preview with nothing recorded, or mid-take, says so', (tester) async {
      final room = await hostRoom(tester);
      await room.controller.preview();
      expect(room.events.whereType<KaraokeNotice>().last.title, 'No Recording');

      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      await room.controller.preview();
      expect(room.events.whereType<KaraokeNotice>().last.title, 'Still Recording');
    });

    controllerTest('only the idle host can move the track, and the room follows', (tester) async {
      final room = await hostRoom(tester);
      await room.controller.seek(30000);

      expect(room.backing.log.last, 'seek 30000');
      expect(room.emittedData('seek_track'), [
        {'studioId': 'room-1', 'positionMs': 30000},
      ]);
      expect(room.controller.positionMs.value, 30000);

      // Not mid-take.
      await room.controller.toggleRecord();
      await room.controller.onCountdownComplete();
      await room.controller.seek(5000);
      expect(room.emittedData('seek_track'), hasLength(1));
    });

    controllerTest('a seek by the host moves our track; our own echo does not', (tester) async {
      final room = _Room(guestArgs);
      await room.settle(tester);
      room.joined(owner: 'x', musicId: 'm1');
      await room.settle(tester);

      room.socket.fire('track_seeked', {'positionMs': 42000, 'seekedBy': 'x'});
      expect(room.backing.log.last, 'seek 42000');
      expect(room.controller.positionMs.value, 42000);

      room.socket.fire('track_seeked', {'positionMs': 1000, 'seekedBy': 'me'});
      expect(room.backing.log.last, 'seek 42000');

      // A guest can't seek.
      await room.controller.seek(9000);
      expect(room.emittedData('seek_track'), isEmpty);
    });
  });

  group('as a singer or listener', () {
    Future<_Room> guest(WidgetTester tester, {String role = 'SINGER'}) async {
      final room = _Room(guestArgs);
      room.socket.ackReplies['audio_chunk'] = (_) => <String, Object?>{};
      await room.settle(tester);
      room.joined(
        owner: 'host',
        musicId: 'm1',
        users: [
          {'userId': 'me', 'name': 'Mina', 'role': role, 'isConnected': true},
        ],
      );
      await room.settle(tester);
      return room;
    }

    controllerTest(
      'a singer’s mic and the track start with the host’s take, and it is sent on stop',
      (tester) async {
        final room = await guest(tester);
        room.recorder.file = '/tmp/singer.m4a';

        room.socket.fire('recording_started', {
          'performers': [
            {'userId': 'host', 'name': 'Hana'},
          ],
        });
        await room.settle(tester);
        expect(room.recorder.log, ['start']);
        expect(room.backing.log.last, 'play');
        expect(room.state.isRecording, isTrue);
        expect(room.state.performers, ['Hana']);

        await tester.pump(const Duration(seconds: 2));
        room.socket.fire('recording_stopped', {'studioId': 'room-1'});
        await tester.pump(const Duration(seconds: 1));
        await room.settle(tester);

        expect(room.recorder.log, ['start', 'stop']);
        expect(room.backing.log, containsAllInOrder(['play', 'pause']));
        expect(room.state.performers, isEmpty);
        expect(room.state.takes.single.uploaded, isTrue);
        expect(room.state.uploadPhase, UploadPhase.complete);
        expect(room.emittedData('audio_chunk'), hasLength(1));
      },
    );

    controllerTest('a listener only hears the track', (tester) async {
      final room = await guest(tester, role: 'LISTENER');

      room.socket.fire('recording_started', {});
      await room.settle(tester);
      expect(room.backing.log.last, 'play');
      expect(room.recorder.log, isEmpty);

      room.socket.fire('recording_stopped', {});
      await room.settle(tester);
      expect(room.backing.log, containsAllInOrder(['play', 'pause']));
      expect(room.recorder.log, isEmpty);
      expect(room.state.takes, isEmpty);
    });

    controllerTest('a late joiner plays as soon as the track is ready', (tester) async {
      final room = _Room(guestArgs);
      final gate = Completer<Duration?>();
      room.backing.loads = (_) => gate.future;
      await room.settle(tester);

      room.joined(owner: 'host', musicId: 'm1', roomState: 'RECORDING');
      await room.settle(tester);
      expect(room.backing.log, isNot(contains('play')));

      gate.complete(const Duration(seconds: 200));
      await room.settle(tester);
      expect(room.backing.log.last, 'play');
    });

    controllerTest('a countdown from the room ticks down for a listener', (tester) async {
      final room = await guest(tester, role: 'LISTENER');

      room.socket.fire('countdown_started', {'seconds': 3});
      expect(room.state.isCountingDown, isTrue);
      expect(room.state.countdownSeconds, 3);

      await tester.pump(const Duration(seconds: 1));
      expect(room.state.countdownSeconds, 2);
      await tester.pump(const Duration(seconds: 1));
      expect(room.state.countdownSeconds, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(room.state.isCountingDown, isFalse);
    });

    controllerTest('a singer’s countdown is the overlay’s, and ends when it completes', (
      tester,
    ) async {
      final room = await guest(tester);
      room.socket.fire('countdown_started', {'seconds': 3});
      await tester.pump(const Duration(seconds: 2));
      expect(room.state.countdownSeconds, 3, reason: 'the overlay counts, not the controller');

      await room.controller.onCountdownComplete();
      expect(room.state.isCountingDown, isFalse);
      expect(room.recorder.log, isEmpty, reason: 'only the host starts on GO!');
    });

    controllerTest('leaving as a guest tells the room, and the take stops', (tester) async {
      final room = await guest(tester);
      room.socket.fire('recording_started', {});
      await room.settle(tester);

      room.controller.leave();
      expect(room.emittedData('leave_studio'), hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      expect(room.recorder.log, contains('stop'));
    });
  });

  group('singer requests', () {
    controllerTest('a listener asks, can take it back, and is told of an answer', (tester) async {
      final room = _Room(guestArgs);
      await room.settle(tester);
      room.joined(owner: 'host', musicId: 'm1');
      await room.settle(tester);

      room.controller.requestSinger();
      expect(room.state.hasRequestedSinger, isTrue);
      expect(room.emittedData('request_singer'), [
        {'studioId': 'room-1'},
      ]);

      room.socket.fire('singer_approved', {'userId': 'someone-else'});
      expect(room.state.role, StudioRole.listener, reason: 'not ours');

      room.socket.fire('singer_approved', {'userId': 'me'});
      await room.settle(tester);
      expect(room.state.role, StudioRole.singer);
      expect(room.state.hasRequestedSinger, isFalse);
      expect(room.events.whereType<KaraokeNotice>().last.title, 'Approved');
    });

    controllerTest('a denial says so', (tester) async {
      final room = _Room(guestArgs);
      await room.settle(tester);
      room.controller.requestSinger();
      room.socket.fire('singer_rejected', {'userId': 'me'});
      await room.settle(tester);

      expect(room.state.hasRequestedSinger, isFalse);
      expect(room.events.whereType<KaraokeNotice>().last.title, 'Request Denied');
    });

    controllerTest('an approval of a request we cancelled asks before changing our role', (
      tester,
    ) async {
      final room = _Room(guestArgs);
      await room.settle(tester);
      room.controller
        ..requestSinger()
        ..cancelSingerRequest();
      expect(room.emittedData('cancel_singer_request'), hasLength(1));
      expect(room.state.hasRequestedSinger, isFalse);

      room.socket.fire('singer_approved', {'userId': 'me'});
      await room.settle(tester);
      expect(room.state.role, StudioRole.listener);
      final prompt = room.events.whereType<KaraokePrompt>().single;
      expect(prompt.action, PromptAction.becomeSinger);

      room.controller.becomeSinger();
      expect(room.state.role, StudioRole.singer);
    });

    controllerTest('a denial of a request we cancelled is old news', (tester) async {
      final room = _Room(guestArgs);
      await room.settle(tester);
      room.controller
        ..requestSinger()
        ..cancelSingerRequest();
      room.socket.fire('singer_rejected', {'userId': 'me'});
      await room.settle(tester);
      expect(room.events.whereType<KaraokeNotice>(), isEmpty);
    });

    controllerTest('the host collects requests, answers them, and loses withdrawn ones', (
      tester,
    ) async {
      final room = await hostRoom(tester);

      room.socket
        ..fire('singer_request', {
          'userId': 'u1',
          'user': {'name': 'Ari'},
        })
        ..fire('singer_request', {
          'userId': 'u1',
          'user': {'name': 'Ari'},
        })
        ..fire('singer_request', {'userId': 'u2'});
      expect(room.state.singerRequests.map((r) => r.userName), ['Ari', 'Someone']);

      room.controller.approveSinger('u1');
      expect(room.emittedData('approve_singer'), [
        {'studioId': 'room-1', 'userId': 'u1'},
      ]);
      expect(room.state.singerRequests.map((r) => r.userId), ['u2']);

      room.socket.fire('singer_request_cancelled', {'userId': 'u2'});
      expect(room.state.singerRequests, isEmpty);

      room.socket.fire('singer_request', {'userId': 'u3'});
      room.controller.denySinger('u3');
      expect(room.emittedData('reject_singer'), [
        {'studioId': 'room-1', 'userId': 'u3'},
      ]);
    });

    controllerTest('pending requests come with a join, so a reconnecting host keeps them', (
      tester,
    ) async {
      final room = _Room(hostArgs);
      await room.settle(tester);
      room.joined(
        musicId: 'm1',
        pending: [
          {'userId': 'u1', 'name': 'Ari'},
        ],
      );
      expect(room.state.singerRequests.single.userName, 'Ari');
    });

    controllerTest('requests are the host’s alone', (tester) async {
      final room = _Room(guestArgs);
      await room.settle(tester);
      room.joined(owner: 'host', musicId: 'm1');
      room.socket.fire('singer_request', {'userId': 'u1'});
      expect(room.state.singerRequests, isEmpty);
    });
  });

  group('errors from the room', () {
    controllerTest('a wrong key opens the invalid key dialog', (tester) async {
      final room = _Room(guestArgs);
      await room.settle(tester);
      room.socket.fire('join_studio_failed', {'message': 'Invalid studio key'});
      await room.settle(tester);
      expect(room.events.whereType<InvalidKeyEvent>(), hasLength(1));
    });

    controllerTest('a room that has closed offers to go home', (tester) async {
      final room = _Room(guestArgs);
      await room.settle(tester);
      room.socket.fire('error', {'message': 'Studio has been closed'});
      await room.settle(tester);
      final prompt = room.events.whereType<KaraokePrompt>().single;
      expect(prompt.title, 'Studio Closed');
      expect(prompt.action, PromptAction.home);
    });

    controllerTest('a withdrawn request the host tried to answer is a quiet note', (tester) async {
      final room = await hostRoom(tester);
      room.socket.fire('approve_singer_failed', {'message': 'x', 'code': 'REQUEST_NOT_PENDING'});
      await room.settle(tester);
      expect(room.events.whereType<KaraokeNotice>().single.title, 'Request withdrawn');
    });

    controllerTest('other failures are logged, not shown', (tester) async {
      final room = await hostRoom(tester);
      room.socket.fire('seek_track_failed', {'message': 'Only the host can seek'});
      await room.settle(tester);
      expect(room.events, isEmpty);
    });
  });

  group('solo practice', () {
    controllerTest('records without a room, keeps the take on the device, and cannot save it', (
      tester,
    ) async {
      final room = _Room(const KaraokeArgs(songId: 'm1'));
      await room.settle(tester);

      await room.controller.toggleRecord();
      expect(room.state.isCountingDown, isFalse, reason: 'no room to count down in');
      expect(room.recorder.log, ['start']);
      expect(room.backing.log.last, 'play');

      final stop = room.controller.toggleRecord();
      await tester.pump(const Duration(seconds: 1));
      await stop;
      await room.settle(tester);

      expect(room.state.takes, hasLength(1));
      expect(room.uploads.uploads, isEmpty);
      expect(room.socket.emitted, isEmpty);
      expect(room.events.whereType<KaraokeNotice>().single.title, 'Take Captured');

      await room.controller.save();
      expect(room.events.whereType<KaraokeNotice>().last.title, 'No Room to Publish To');
    });
  });

  group('state', () {
    test('mode follows what the screen is doing', () {
      const idle = KaraokeState(role: StudioRole.producer);
      expect(idle.mode, ControlsMode.idle);
      expect(idle.copyWith(isCountingDown: true).mode, ControlsMode.countdown);
      expect(idle.copyWith(isRecording: true).mode, ControlsMode.recording);
      expect(
        idle
            .copyWith(
              takes: [const Take(id: '1', path: 'p', seconds: 1, timestampMs: 1)],
            )
            .mode,
        ControlsMode.takeReady,
      );
      // A singer never has a take-ready row.
      expect(
        const KaraokeState(
          role: StudioRole.singer,
          takes: [Take(id: '1', path: 'p', seconds: 1, timestampMs: 1)],
        ).mode,
        ControlsMode.idle,
      );
    });

    test('copyWith can clear a nullable field', () {
      const s = KaraokeState(
        role: StudioRole.listener,
        error: 'x',
        hostName: 'h',
        activeTakeId: 't',
      );
      final cleared = s.copyWith(error: null, hostName: null, activeTakeId: null);
      expect(cleared.error, isNull);
      expect(cleared.hostName, isNull);
      expect(cleared.activeTakeId, isNull);
      expect(s.copyWith(isLoading: false).error, 'x', reason: 'left alone when not mentioned');
    });

    test('args compare by value, so one room is one controller', () {
      expect(
        const KaraokeArgs(studioId: 'a', songId: 'b', queueSongIds: ['c']),
        const KaraokeArgs(studioId: 'a', songId: 'b', queueSongIds: ['c']),
      );
      expect(const KaraokeArgs(studioId: 'a'), isNot(const KaraokeArgs(studioId: 'b')));
    });
  });
}
