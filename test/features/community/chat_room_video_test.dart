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
import 'package:chumme/features/community/data/room_message.dart';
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

  test('a pending reply is used, and cleared', () async {
    final parent = RoomMessage(id: 'p1', content: 'hi', createdAt: DateTime(2026), authorId: 'u2');
    controller().startReply(parent);

    await controller().sendVideo(video);

    expect((socket.emitted.last.$2 as Map)['parentMessageId'], 'p1');
    expect(state().messages.single.parentMessageId, 'p1');
    expect(state().replyingTo, isNull);
  });

  test('a clip over the admin limit is refused before uploading', () async {
    final tooLong = PickedVideo(
      file: File('/tmp/long.mp4'),
      contentType: 'video/mp4',
      duration: communityAdminVideoMaxDuration + const Duration(seconds: 1),
    );

    expect(
      await controller().sendVideo(tooLong),
      'Videos can be up to ${communityAdminVideoMaxDuration.inSeconds} seconds.',
    );
    expect(uploads.uploads, isEmpty);
    expect(state().messages, isEmpty);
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
