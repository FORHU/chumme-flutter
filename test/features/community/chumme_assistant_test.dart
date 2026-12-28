import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/features/community/data/chumme_assistant.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/providers/chat_room_controller.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_repository.dart';
import 'fake_room_socket.dart';

void main() {
  group('RoomMessage.isAssistant', () {
    Map<String, dynamic> json(Map<String, dynamic> extra) => {
      'id': 'm1',
      'content': 'Hi!',
      'createdAt': '2026-12-28T00:00:00Z',
      'author': {'id': 'bot', 'username': 'chumme'},
      ...extra,
    };

    test('reads isAssistant, and isChumme / isSystem from older servers', () {
      expect(RoomMessage.fromJson(json({'isAssistant': true})).isAssistant, isTrue);
      expect(RoomMessage.fromJson(json({'isChumme': true})).isAssistant, isTrue);
      expect(RoomMessage.fromJson(json({'isSystem': true})).isAssistant, isTrue);
      expect(RoomMessage.fromJson(json({})).isAssistant, isFalse);
    });

    test('survives copyWith', () {
      final m = RoomMessage.fromJson(json({'isAssistant': true}));
      expect(m.copyWith(replyCount: 3).isAssistant, isTrue);
    });
  });

  group('ChummeStatus / ChummeRoomSettings', () {
    test('parses a status, and drops one it does not understand', () {
      final s = ChummeStatus.fromJson({
        'questionMessageId': 'q',
        'postId': 'p',
        'state': 'thinking',
      })!;
      expect((s.questionMessageId, s.postId, s.state), ('q', 'p', ChummeState.thinking));
      expect(
        ChummeStatus.fromJson({'questionMessageId': 'q', 'postId': 'p', 'state': '?'}),
        isNull,
      );
      expect(ChummeStatus.fromJson({'postId': 'p', 'state': 'done'}), isNull);
    });

    test('only refusals have something to tell the asker', () {
      ChummeStatus of(ChummeState s) => ChummeStatus(questionMessageId: 'q', postId: 'p', state: s);
      expect(of(ChummeState.thinking).notice, isNull);
      expect(of(ChummeState.done).notice, isNull);
      expect(of(ChummeState.limited).notice, contains('few minutes'));
      expect(of(ChummeState.disabled).notice, contains('turned off'));
      expect(of(ChummeState.failed).notice, contains("couldn't answer"));
    });

    test('settings: on unless the server says off; @chumme by default', () {
      expect(ChummeRoomSettings.fromJson(null), isNull);
      final s = ChummeRoomSettings.fromJson({'canEdit': true, 'note': 'hype'})!;
      expect((s.enabled, s.canEdit, s.note, s.mention), (true, true, 'hype', '@chumme'));
      final off = ChummeRoomSettings.fromJson({'enabled': false, 'username': 'chumme.ai'})!;
      expect((off.enabled, off.mention), (false, '@chumme.ai'));
    });
  });

  group('in a room', () {
    const args = (roomId: 'r1', roomName: 'ATEEZ PH');
    const me = AppUser(id: 'me', email: 'me@x.y', username: 'me', name: 'Me');

    late FakeRepository repo;
    late FakeRoomSocket socket;
    late ProviderContainer container;

    ChatRoomState state() => container.read(chatRoomControllerProvider(args));
    ChatRoomController controller() => container.read(chatRoomControllerProvider(args).notifier);
    Future<void> settle() => Future<void>.delayed(Duration.zero);

    setUp(() {
      repo = FakeRepository();
      socket = FakeRoomSocket(connected: true);
      container = ProviderContainer(
        overrides: [
          communityRepositoryProvider.overrideWithValue(repo),
          ensureRoomSocketProvider.overrideWithValue(() async => socket),
          currentUserProvider.overrideWithValue(me),
        ],
      );
      addTearDown(container.dispose);
      container.listen(chatRoomControllerProvider(args), (_, _) {});
    });

    final post = RoomMessage(
      id: 'post',
      content: 'Who is going to Manila?',
      createdAt: DateTime(2026),
      authorId: 'u2',
    );

    Future<void> joined({Map<String, dynamic>? assistant}) async {
      repo.history.complete([post]);
      await settle();
      socket.fire('join_room_success', {'room_id': 'r1', 'assistant': ?assistant});
    }

    void status(String state, {String question = 'q1', String room = 'r1'}) => socket.fire(
      'chumme_status',
      {'room_id': room, 'questionMessageId': question, 'postId': 'post', 'state': state},
    );

    test('join_room_success brings Chumme\'s settings; old servers mean "on"', () async {
      await joined();
      expect(state().assistant.enabled, isTrue);
      expect(state().assistant.canEdit, isFalse);

      socket.fire('join_room_success', {
        'room_id': 'r1',
        'assistant': {'enabled': false, 'canEdit': true, 'username': 'chumme'},
      });
      expect(state().assistant.enabled, isFalse);
      expect(state().assistant.canEdit, isTrue);
    });

    test('"thinking" shows under the post until Chumme\'s comment lands', () async {
      await joined();
      status('thinking');
      expect(state().chummeThinking, {'post'});

      status('thinking', room: 'elsewhere');
      expect(state().chummeThinking, {'post'}, reason: 'another room is not this one');

      socket.fire('send_message_to_room', {
        'id': 'answer',
        'room_id': 'r1',
        'content': 'Doors open at 6!',
        'authorId': 'bot',
        'parentMessageId': 'post',
        'isAssistant': true,
      });
      expect(state().chummeThinking, isEmpty);
      expect(state().messages.single.replyCount, 1);
    });

    test('an older server\'s answer under my name is not my own echo', () async {
      await joined();
      await controller().loadComments('post');
      expect(controller().sendComment(state().messages.single, '@chumme hi'), isTrue);

      // Chumme's answer, saved under the asker's account, arrives first.
      socket.fire('send_message_to_room', {
        'id': 'answer',
        'room_id': 'r1',
        'content': 'Hey!',
        'authorId': 'me',
        'parentMessageId': 'post',
        'isSystem': true,
      });
      final items = state().comments['post']!.items;
      expect(items.map((c) => (c.isAssistant, c.isPending)), [(false, true), (true, false)]);
    });

    test('a refusal tells the asker; a failure only tells whoever asked', () async {
      await joined();
      status('limited');
      expect(state().chummeNotice?.message, contains('few minutes'));

      final before = state().chummeNotice;
      status('failed', question: 'someone-elses');
      expect(state().chummeNotice, same(before), reason: 'not my question');

      await controller().loadComments('post');
      socket.fire('send_message_to_room', {
        'id': 'mine',
        'room_id': 'r1',
        'content': '@chumme hi',
        'authorId': 'me',
        'parentMessageId': 'post',
      });
      status('thinking', question: 'mine');
      status('failed', question: 'mine');
      expect(state().chummeThinking, isEmpty);
      expect(state().chummeNotice?.message, contains("couldn't answer"));
    });

    test('"thinking" gives up on its own if no answer comes', () {
      fakeAsync((async) {
        // Its own container, made inside the fake clock's zone.
        final repo = FakeRepository();
        final socket = FakeRoomSocket(connected: true);
        final container = ProviderContainer(
          overrides: [
            communityRepositoryProvider.overrideWithValue(repo),
            ensureRoomSocketProvider.overrideWithValue(() async => socket),
            currentUserProvider.overrideWithValue(me),
          ],
        );
        container.listen(chatRoomControllerProvider(args), (_, _) {});
        repo.history.complete([post]);
        async.flushMicrotasks();
        socket.fire('join_room_success', {'room_id': 'r1'});
        socket.fire('chumme_status', {
          'room_id': 'r1',
          'questionMessageId': 'q1',
          'postId': 'post',
          'state': 'thinking',
        });
        ChatRoomState read() => container.read(chatRoomControllerProvider(args));
        expect(read().chummeThinking, {'post'});

        async.elapse(ChatRoomController.chummeThinkingTimeout - const Duration(seconds: 1));
        expect(read().chummeThinking, {'post'});
        async.elapse(const Duration(seconds: 2));
        expect(read().chummeThinking, isEmpty);
        container.dispose();
      });
    });

    test('an admin turns Chumme off and sets its note', () async {
      await joined(assistant: {'enabled': true, 'canEdit': true});
      await controller().updateAssistant(enabled: false, note: 'Be upbeat');
      expect(repo.calls.last, 'assistant r1 enabled=false note=Be upbeat');
      expect(state().assistant.enabled, isFalse);
      expect(state().assistant.note, 'Be upbeat');
    });
  });
}
