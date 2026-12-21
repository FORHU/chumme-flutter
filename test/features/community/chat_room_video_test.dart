import 'dart:async';
import 'dart:io';

import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/api/json.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/files/device_files.dart';
import 'package:chumme/core/files/file_upload_repository.dart';
import 'package:chumme/features/community/data/chat_limits.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/providers/chat_room_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_repository.dart';
import 'fake_room_socket.dart';
import 'fake_voice_recorder.dart';

void main() {
  const args = (roomId: 'r1', roomName: 'BTS Army');
  const me = AppUser(id: 'me', email: 'me@x.y', username: 'me', name: 'Me');
  final video = PickedVideo(
    file: File('/tmp/clip.mp4'),
    contentType: 'video/mp4',
    duration: const Duration(seconds: 12),
  );

  late FakeRepository repo;
  late FakeFileUploadRepository uploads;
  late FakeRoomSocket socket;
  late ProviderContainer container;

  ChatRoomState state() => container.read(chatRoomControllerProvider(args));
  ChatRoomController controller() => container.read(chatRoomControllerProvider(args).notifier);
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() async {
    repo = FakeRepository();
    uploads = FakeFileUploadRepository()
      ..answer = () async =>
          const UploadedFile(id: 'video-1', fileUrl: 'https://cdn.test/videos/clip.mp4');
    socket = FakeRoomSocket(connected: true);
    container = ProviderContainer(
      overrides: [
        communityRepositoryProvider.overrideWithValue(repo),
        fileUploadRepositoryProvider.overrideWithValue(uploads),
        ensureRoomSocketProvider.overrideWithValue(() async => socket),
        currentUserProvider.overrideWithValue(me),
      ],
    );
    addTearDown(container.dispose);
    container.listen(chatRoomControllerProvider(args), (_, _) {});
    repo.history.complete(const []);
    await settle();
    socket.fire('join_room_success', {'room_id': 'r1'});
  });

  test('uploads the clip as a video, then sends it by file id', () async {
    final error = await controller().sendVideo(video);

    expect(error, isNull);
    expect(uploads.uploads, [
      (path: '/tmp/clip.mp4', category: 'videos', contentType: 'video/mp4', filename: 'clip.mp4'),
    ]);
    final (event, payload) = socket.emitted.last;
    expect(event, 'send_message_to_room');
    expect(payload, {
      'room_id': 'r1',
      'message': 'Video Message',
      'roomName': 'BTS Army',
      'videoMessageId': 'video-1',
      'duration': 12,
    });
  });

  test('shows the video bubble, playable from the uploaded file', () async {
    await controller().sendVideo(video);

    final bubble = state().messages.single;
    expect(bubble.isOptimistic, isTrue);
    expect(bubble.authorId, 'me');
    expect(bubble.videoNote!.duration, 12);
    expect(bubble.videoNote!.videoUrl, 'https://cdn.test/videos/clip.mp4');
  });

  test('the echo replaces the bubble instead of doubling it', () async {
    await controller().sendVideo(video);
    socket.fire('send_message_to_room', {
      'id': 'm1',
      'room_id': 'r1',
      'content': 'Video Message',
      'authorId': 'me',
      'videoMessage': {
        'fileUrl': 'https://cdn.test/videos/clip.mp4',
        'metaData': {'duration': 12},
      },
    });

    final messages = state().messages;
    expect(messages.map((m) => m.id), ['m1']);
    expect(messages.single.videoNote!.videoUrl, 'https://cdn.test/videos/clip.mp4');
  });

  group('a portrait clip', () {
    final portrait = PickedVideo(
      file: File('/tmp/clip.mp4'),
      contentType: 'video/mp4',
      duration: const Duration(seconds: 12),
      aspectRatio: 9 / 16,
    );
    Json echo(Json meta) => {
      'id': 'm1',
      'room_id': 'r1',
      'content': 'Video Message',
      'authorId': 'me',
      'videoMessage': {
        'fileUrl': 'https://cdn.test/videos/clip.mp4',
        'metaData': {'duration': 12, ...meta},
      },
    };

    test('is tall from the moment it is sent', () async {
      await controller().sendVideo(portrait);

      expect(state().messages.single.videoNote!.aspectRatio, 9 / 16);
    });

    test('stays tall when the echo has no poster to measure', () async {
      await controller().sendVideo(portrait);
      socket.fire('send_message_to_room', echo({}));

      final note = state().messages.single.videoNote!;
      expect(state().messages.single.id, 'm1');
      expect(note.aspectRatio, 9 / 16);
    });

    test("takes the server's shape when it has one", () async {
      await controller().sendVideo(portrait);
      socket.fire(
        'send_message_to_room',
        echo({'posterUrl': 'https://cdn.test/p.jpg', 'width': 720, 'height': 1080}),
      );

      final note = state().messages.single.videoNote!;
      expect(note.aspectRatio, 720 / 1080);
      expect(note.posterUrl, 'https://cdn.test/p.jpg');
    });
  });

  test('it goes out as a post of its own, not a comment', () async {
    await controller().sendVideo(video);

    expect((socket.emitted.last.$2 as Map)['parentMessageId'], isNull);
    expect(state().messages.single.parentMessageId, isNull);
  });

  test('a clip over the admin limit is sent, shown at the length the server keeps', () async {
    final long = PickedVideo(
      file: File('/tmp/long.mp4'),
      contentType: 'video/mp4',
      duration: const Duration(seconds: 95),
    );

    expect(await controller().sendVideo(long), isNull);
    expect(uploads.uploads, hasLength(1));
    // The server trims it to its first 30 seconds.
    expect(
      state().messages.single.videoNote?.duration,
      communityAdminVideoMaxDuration.inSeconds.toDouble(),
    );
    expect((socket.emitted.last.$2 as Map)['duration'], communityAdminVideoMaxDuration.inSeconds);
  });

  group('a clip the server cuts down', () {
    final long = PickedVideo(
      file: File('/tmp/long.mp4'),
      contentType: 'video/mp4',
      duration: const Duration(seconds: 60),
      aspectRatio: 9 / 16,
    );

    test('shows as processing, with the uncut upload not playable', () async {
      await controller().sendVideo(long);

      final note = state().messages.single.videoNote!;
      expect(note.processing, isTrue);
      expect(note.videoUrl, isNull, reason: 'the upload is the whole minute');
      expect(note.aspectRatio, 9 / 16);
    });

    test("the echo brings the server's cut, ready to play", () async {
      await controller().sendVideo(long);
      socket.fire('send_message_to_room', {
        'id': 'm1',
        'room_id': 'r1',
        'content': 'Video Message',
        'authorId': 'me',
        'videoNote': {'duration': 30.0, 'videoUrl': 'https://cdn.test/videos/long-first30s.mp4'},
      });

      final message = state().messages.single;
      expect(message.id, 'm1');
      expect(message.videoNote!.processing, isFalse);
      expect(message.videoNote!.videoUrl, 'https://cdn.test/videos/long-first30s.mp4');
    });

    test("a cut the server couldn't make marks the bubble not sent", () async {
      await controller().sendVideo(long);
      socket.fire('error', {'message': "Couldn't shorten this video to 30 seconds."});

      final message = state().messages.single;
      expect(message.sendError, "Couldn't shorten this video to 30 seconds.");
      expect(message.videoNote!.processing, isFalse, reason: 'no cut is coming');
      expect(message.videoNote!.videoUrl, isNull);
    });
  });

  group('a refused send', () {
    test('fails the oldest pending message, not a later one', () async {
      expect(controller().send('first'), isTrue);
      expect(controller().send('second'), isTrue);

      socket.fire('error', {'message': 'Access denied'});

      final [first, second] = state().messages;
      expect(first.sendError, 'Access denied');
      expect(second.sendError, isNull);
    });

    test('the next echo replaces the next pending message, not the failed one', () async {
      controller().send('first');
      controller().send('second');
      socket.fire('error', {'message': 'Access denied'});
      socket.fire('send_message_to_room', {
        'id': 'm2',
        'room_id': 'r1',
        'content': 'second',
        'authorId': 'me',
      });

      final [failed, echoed] = state().messages;
      expect(failed.sendError, 'Access denied');
      expect(echoed.id, 'm2');
    });

    test('a removed failure leaves the room as it was', () async {
      controller().send('first');
      socket.fire('error', {'message': 'Access denied'});

      controller().removeFailed(state().messages.single.id);

      expect(state().messages, isEmpty);
    });

    test("remove doesn't touch a message that went through", () async {
      controller().send('first');
      final id = state().messages.single.id;

      controller().removeFailed(id);

      expect(state().messages.single.id, id);
    });
  });

  test('a failed upload sends nothing and says why', () async {
    uploads.answer = () async =>
        throw ApiException(message: 'File too large', kind: ApiErrorKind.server);

    final error = await controller().sendVideo(video);

    expect(error, 'Could not send video: File too large');
    expect(state().messages, isEmpty);
    expect(socket.emitted.where((e) => e.$1 == 'send_message_to_room'), isEmpty);
  });

  test('an unexpected failure still comes back as a message', () async {
    uploads.answer = () async => throw const FormatException('boom');

    expect(await controller().sendVideo(video), 'Could not send video.');
    expect(state().messages, isEmpty);
  });

  group('upload progress', () {
    late Completer<UploadedFile> done;

    setUp(() {
      done = Completer<UploadedFile>();
      uploads.answer = () => done.future;
    });

    test('is tracked from the start, and cleared once the video is sent', () async {
      final sending = controller().sendVideo(video);
      await settle();

      expect(state().videoUpload, isNotNull);
      expect(state().videoUpload!.fraction, isNull, reason: 'size not known yet');

      uploads.onProgress!(0, 1000);
      uploads.onProgress!(420, 1000);
      expect(state().videoUpload!.percent, 42);
      expect(state().videoUpload!.fraction, closeTo(0.42, 1e-9));

      uploads.onProgress!(1000, 1000);
      expect(state().videoUpload!.isFinishing, isTrue);

      done.complete(const UploadedFile(id: 'video-1', fileUrl: 'https://cdn.test/v.mp4'));
      expect(await sending, isNull);
      expect(state().videoUpload, isNull);
      expect(state().messages, hasLength(1));
    });

    test('redraws per whole percent, not per chunk', () async {
      final sending = controller().sendVideo(video);
      await settle();
      uploads.onProgress!(0, 100000);

      var changes = 0;
      container.listen(chatRoomControllerProvider(args), (_, _) => changes++);
      for (var sent = 1; sent < 1000; sent++) {
        uploads.onProgress!(sent, 100000);
      }

      expect(changes, lessThanOrEqualTo(1), reason: '999 chunks inside the first percent');
      done.complete(const UploadedFile(id: 'video-1', fileUrl: 'https://cdn.test/v.mp4'));
      await sending;
    });

    test('is cleared when the upload fails', () async {
      final sending = controller().sendVideo(video);
      await settle();
      done.completeError(ApiException(message: 'File too large', kind: ApiErrorKind.server));

      expect(await sending, 'Could not send video: File too large');
      expect(state().videoUpload, isNull);
    });

    test('a second video is refused while one is uploading', () async {
      final first = controller().sendVideo(video);
      await settle();

      expect(await controller().sendVideo(video), 'A video is already uploading.');
      expect(uploads.uploads, hasLength(1));
      done.complete(const UploadedFile(id: 'video-1', fileUrl: 'https://cdn.test/v.mp4'));
      await first;
    });
  });

  group('cancelling', () {
    setUp(() {
      // Ends the way Dio does when its token is cancelled.
      uploads.answer = () async {
        await uploads.cancelToken!.whenCancel;
        throw ApiException(message: 'Request was cancelled', kind: ApiErrorKind.cancelled);
      };
    });

    test('sends nothing, says nothing, and clears the bar', () async {
      final sending = controller().sendVideo(video);
      await settle();
      controller().cancelVideoUpload();

      expect(await sending, isNull, reason: 'the user chose this; no error toast');
      expect(uploads.cancelToken!.isCancelled, isTrue);
      expect(state().videoUpload, isNull);
      expect(state().messages, isEmpty);
      expect(socket.emitted.where((e) => e.$1 == 'send_message_to_room'), isEmpty);
    });

    test('leaving the room stops the upload', () async {
      unawaited(controller().sendVideo(video));
      await settle();
      final token = uploads.cancelToken!;

      container.dispose();

      expect(token.isCancelled, isTrue);
    });
  });

  test("a photo goes out with its size, so the feed doesn't cut it square", () async {
    socket.fire('join_room_success', {
      'room_id': 'r1',
      'mediaLimits': {'isAdmin': true},
    });

    final error = await controller().sendPhoto(
      PickedImage(
        file: File('/tmp/photo.jpg'),
        contentType: 'image/jpeg',
        width: 1536,
        height: 2048,
      ),
    );

    expect(error, isNull);
    final payload = socket.emitted.last.$2! as Map;
    expect(payload['imageWidth'], 1536);
    expect(payload['imageHeight'], 2048);
  });

  test('going offline during the upload keeps the message from being posted', () async {
    uploads.answer = () async {
      socket.serverDisconnect();
      return const UploadedFile(id: 'video-1', fileUrl: 'https://cdn.test/videos/clip.mp4');
    };

    final error = await controller().sendVideo(video);

    expect(error, 'You went offline before the video message could send. Please try again.');
    expect(state().messages, isEmpty, reason: 'a bubble for a message that never left');
    expect(socket.emitted.where((e) => e.$1 == 'send_message_to_room'), isEmpty);
  });
}
