import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/files/file_upload_repository.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/providers/chat_room_controller.dart';
import 'package:chumme/features/community/providers/voice_recording.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_repository.dart';
import 'fake_room_socket.dart';
import 'fake_voice_recorder.dart';

void main() {
  const args = (roomId: 'r1', roomName: 'BTS Army');
  const me = AppUser(id: 'me', email: 'me@x.y', username: 'me', name: 'Me');
  const take = VoiceTake(path: '/tmp/voice-1.m4a', duration: 3, waveform: [0.2, 0.8]);

  late FakeRepository repo;
  late FakeFileUploadRepository uploads;
  late FakeRoomSocket socket;
  late ProviderContainer container;

  ChatRoomState state() => container.read(chatRoomControllerProvider(args));
  ChatRoomController controller() => container.read(chatRoomControllerProvider(args).notifier);
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() async {
    repo = FakeRepository();
    uploads = FakeFileUploadRepository();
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

  test('uploads the take as a recording, then sends it by file id', () async {
    final error = await controller().sendVoice(take);

    expect(error, isNull);
    expect(uploads.uploads, [
      (
        path: '/tmp/voice-1.m4a',
        category: 'recordings',
        contentType: 'audio/mp4',
        filename: 'voice-1.m4a',
      ),
    ]);
    final (event, payload) = socket.emitted.last;
    expect(event, 'send_message_to_room');
    expect(payload, {
      'room_id': 'r1',
      'message': 'Voice Message',
      'roomName': 'BTS Army',
      'voiceMessageId': 'file-1',
      'duration': 3,
      'waveform': [0.2, 0.8],
    });
  });

  test('shows the voice bubble, playable from the uploaded file', () async {
    await controller().sendVoice(take);

    final bubble = state().messages.single;
    expect(bubble.isOptimistic, isTrue);
    expect(bubble.authorId, 'me');
    expect(bubble.voiceNote!.duration, 3);
    expect(bubble.voiceNote!.waveform, [0.2, 0.8]);
    expect(bubble.voiceNote!.audioUrl, 'https://cdn.test/recordings/take.m4a');
  });

  test('the echo replaces the bubble instead of doubling it', () async {
    await controller().sendVoice(take);
    socket.fire('send_message_to_room', {
      'id': 'm1',
      'room_id': 'r1',
      'content': 'Voice Message',
      'authorId': 'me',
      'voiceMessage': {
        'fileUrl': 'https://cdn.test/recordings/take.m4a',
        'metaData': {
          'duration': 3,
          'waveform': [0.2, 0.8],
        },
      },
    });

    final messages = state().messages;
    expect(messages.map((m) => m.id), ['m1']);
    expect(messages.single.voiceNote!.audioUrl, 'https://cdn.test/recordings/take.m4a');
  });

  test('it goes out as a post of its own, not a comment', () async {
    await controller().sendVoice(take);

    expect((socket.emitted.last.$2 as Map)['parentMessageId'], isNull);
    expect(state().messages.single.parentMessageId, isNull);
  });

  group('as a comment', () {
    final post = RoomMessage(id: 'p1', content: 'Tour update', createdAt: DateTime(2026));

    test('it goes out under its post, not in the feed, and the echo settles it', () async {
      final error = await controller().sendVoice(take, commentOn: post);

      expect(error, isNull);
      final payload = socket.emitted.last.$2! as Map;
      expect(payload['parentMessageId'], 'p1');
      expect(payload['voiceMessageId'], 'file-1');
      expect(payload['message'], 'Voice Message');
      expect(state().messages, isEmpty);
      final pending = state().comments['p1']!.items.single;
      expect(pending.isPending, isTrue);
      expect(pending.voiceNote!.duration, 3);

      socket.fire('send_message_to_room', {
        'id': 'c1',
        'room_id': 'r1',
        'content': 'Voice Message',
        'authorId': 'me',
        'parentMessageId': 'p1',
        'voiceNote': {'duration': 3, 'audioUrl': 'https://cdn.test/recordings/take.m4a'},
      });
      expect(state().comments['p1']!.items.map((c) => c.id), ['c1']);
    });

    test('a refusal marks the comment as not sent', () async {
      await controller().sendVoice(take, commentOn: post);
      socket.fire('not_allowed', {'message': 'Voice messages can be up to 7 seconds'});

      final comment = state().comments['p1']!.items.single;
      expect(comment.sendError, 'Voice messages can be up to 7 seconds');
    });
  });

  test('a failed upload sends nothing and says why', () async {
    uploads.answer = () async =>
        throw ApiException(message: 'File too large', kind: ApiErrorKind.server);

    final error = await controller().sendVoice(take);

    expect(error, 'Could not send voice message: File too large');
    expect(state().messages, isEmpty);
    expect(socket.emitted.where((e) => e.$1 == 'send_message_to_room'), isEmpty);
  });

  test('an unexpected failure still comes back as a message', () async {
    uploads.answer = () async => throw const FormatException('boom');

    expect(await controller().sendVoice(take), 'Could not send voice message.');
    expect(state().messages, isEmpty);
  });

  test('going offline during the upload keeps the message from being posted', () async {
    uploads.answer = () async {
      socket.serverDisconnect();
      return const UploadedFile(id: 'file-1', fileUrl: 'https://cdn.test/x.m4a');
    };

    final error = await controller().sendVoice(take);

    expect(error, 'You went offline before the voice message could send. Please try again.');
    expect(state().messages, isEmpty, reason: 'a bubble for a message that never left');
    expect(socket.emitted.where((e) => e.$1 == 'send_message_to_room'), isEmpty);
  });
}
