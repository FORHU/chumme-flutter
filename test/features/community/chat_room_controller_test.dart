import 'dart:async';

import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/providers/chat_room_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_repository.dart';
import 'fake_room_socket.dart';

RoomMessage msg(String id, {String author = 'u2', String content = 'x'}) =>
    RoomMessage(id: id, content: content, createdAt: DateTime(2026), authorId: author);

void main() {
  const args = (roomId: 'r1', roomName: 'BTS Army');
  const me = AppUser(id: 'me', email: 'me@x.y', username: 'me', name: 'Me');

  late FakeRepository repo;
  late FakeRoomSocket socket;
  late ProviderContainer container;

  ChatRoomState state() => container.read(chatRoomControllerProvider(args));
  ChatRoomController controller() => container.read(chatRoomControllerProvider(args).notifier);

  /// Lets the controller's microtasks and awaits run.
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
    // Keep the autoDispose provider alive, like the open screen does.
    container.listen(chatRoomControllerProvider(args), (_, _) {});
  });

  Future<void> joined({List<RoomMessage> history = const []}) async {
    repo.history.complete(history);
    await settle();
    socket.fire('join_room_success', {'room_id': 'r1'});
  }

  test('only an admin can pin, with at most five shared pins', () async {
    await joined(history: [msg('a')]);
    final message = state().messages.single;
    expect(controller().setPinned(message, true), contains('Only the community admin'));
    expect(state().pins, isEmpty);
    socket.fire('join_room_success', {
      'room_id': 'r1',
      'mediaLimits': {'isAdmin': true},
    });
    expect(controller().setPinned(message, true), isNull);
    expect(state().pins.single.id, 'a');
    for (var i = 1; i < 5; i++) {
      expect(controller().setPinned(msg('pin$i'), true), isNull);
    }
    expect(controller().setPinned(msg('sixth'), true), contains('up to 5'));
    expect(controller().setPinned(message, false), isNull);
    expect(state().pins.length, 4);
  });

  test('posts and comments stay out of chat, including live events', () async {
    repo.posts = [
      RoomMessage(id: 'post', content: 'Owner update', createdAt: DateTime(2026), isPost: true),
    ];
    await joined(history: [msg('chat')]);
    expect(state().posts.single.id, 'post');
    socket.fire('send_message_to_room', {
      'id': 'comment',
      'room_id': 'r1',
      'content': 'Great',
      'authorId': 'u2',
      'parentMessageId': 'post',
      'parentIsPost': true,
    });
    expect(state().messages.map((m) => m.id), ['chat']);
    expect(state().posts.single.replyCount, 1);
    await controller().loadComments('post');
    expect(controller().sendComment(state().posts.single, 'Thanks'), isTrue);
    expect(state().comments['post']!.items.single.content, 'Thanks');
    expect(state().messages.length, 1);
  });

  test('history loads first; the socket attaches only after it lands', () async {
    await settle();
    expect(repo.calls, ['join r1', 'messages r1']);
    expect(state().isLoadingHistory, isTrue);
    expect(socket.log, isEmpty, reason: 'RN gates the socket on !isLoadingHistory');

    repo.history.complete([msg('a')]);
    await settle();
    expect(state().isLoadingHistory, isFalse);
    expect(state().messages.map((m) => m.id), ['a']);
    expect(socket.log.last, 'emit join_room');

    socket.fire('join_room_success', {'room_id': 'r1'});
    expect(state().isJoined, isTrue);
  });

  test('a failed history still attaches the socket and offers a retry', () async {
    repo.history.completeError(ApiException(message: 'down', kind: ApiErrorKind.network));
    await settle();
    expect(state().historyError, 'down');
    expect(socket.log.last, 'emit join_room');

    socket.fire('send_message_to_room', {'id': 'live', 'room_id': 'r1', 'content': 'hi'});
    repo.history = Completer()..complete([msg('a'), msg('live')]);
    await controller().retryHistory();

    expect(state().historyError, isNull);
    expect(state().messages.map((m) => m.id), ['a', 'live']);
  });

  test('send is refused until the room is joined', () async {
    repo.history.complete([]);
    await settle();
    expect(controller().send('hello'), isFalse);
    expect(state().messages, isEmpty);
    expect(socket.emitted.where((e) => e.$1 == 'send_message_to_room'), isEmpty);
  });

  test('our echo replaces the optimistic bubble', () async {
    await joined();
    expect(controller().send('  hello  '), isTrue);
    expect(state().messages.single.isOptimistic, isTrue);
    expect(state().messages.single.content, 'hello');
    expect(socket.emitted.last.$1, 'send_message_to_room');

    socket.fire('send_message_to_room', {
      'id': 'srv1',
      'room_id': 'r1',
      'content': 'hello',
      'authorId': 'me',
    });
    expect(state().messages.map((m) => m.id), ['srv1']);
    expect(state().messages.single.isOptimistic, isFalse);
  });

  test('other people\'s messages append; duplicates are dropped', () async {
    await joined(history: [msg('a')]);
    final live = {'id': 'b', 'room_id': 'r1', 'content': 'yo', 'authorId': 'u2'};
    socket.fire('send_message_to_room', live);
    socket.fire('send_message_to_room', live);
    expect(state().messages.map((m) => m.id), ['a', 'b']);
  });

  test('a reply without parentMessage is linked to the parent in the list', () async {
    await joined(history: [msg('a', content: 'original')]);
    socket.fire('send_message_to_room', {
      'id': 'b',
      'room_id': 'r1',
      'content': 'reply',
      'parentMessageId': 'a',
    });
    expect(state().messages.last.parentMessage?.content, 'original');
  });

  test('a reply goes out with its parent, quoted, and clears the reply', () async {
    await joined(history: [msg('a', content: 'original')]);
    controller().startReply(state().messages.single);
    expect(state().replyingTo?.id, 'a');

    expect(controller().send('agreed'), isTrue);
    expect(state().replyingTo, isNull);
    expect(state().messages.last.parentMessage?.content, 'original');
    final sent = socket.emitted.last.$2! as Map;
    expect(sent['parentMessageId'], 'a');
    expect(sent['message'], 'agreed');
  });

  test('an unsent reply stays pending; a local message can’t be replied to', () async {
    repo.history.complete([msg('a')]);
    await settle();
    controller().startReply(state().messages.single);
    expect(controller().send('later'), isFalse, reason: 'not joined');
    expect(state().replyingTo?.id, 'a');

    controller().cancelReply();
    controller().startReply(RoomMessage.optimistic(content: 'mine'));
    expect(state().replyingTo, isNull);
  });

  test('a live reply bumps its parent’s reply count', () async {
    await joined(history: [msg('a')]);
    socket.fire('send_message_to_room', {
      'id': 'b',
      'room_id': 'r1',
      'content': 'reply',
      'parentMessageId': 'a',
    });
    expect(state().messages.first.replyCount, 1);

    // Our own reply's echo replaces its bubble and counts too.
    controller().startReply(state().messages.first);
    controller().send('me too');
    socket.fire('send_message_to_room', {
      'id': 'c',
      'room_id': 'r1',
      'content': 'me too',
      'authorId': 'me',
      'parentMessageId': 'a',
    });
    expect(state().messages.map((m) => m.id), ['a', 'b', 'c']);
    expect(state().messages.first.replyCount, 2);
  });

  test('deleting our message removes it, clears the reply, and unpins it', () async {
    await joined(history: [msg('a', author: 'me')]);
    final message = state().messages.single;
    socket.fire('join_room_success', {
      'room_id': 'r1',
      'mediaLimits': {'isAdmin': true},
    });
    controller().setPinned(message, true);
    controller().startReply(message);

    await controller().deleteMessage(message);

    expect(repo.calls, contains('delete message a'));
    expect(state().messages, isEmpty);
    expect(state().replyingTo, isNull);
    expect(state().pins, isEmpty);
  });

  test('a refused delete keeps the message', () async {
    await joined(history: [msg('a', author: 'me')]);
    repo.onDeleteMessage = (_) async => throw ApiException(
      message: 'You can only delete your own messages',
      kind: ApiErrorKind.server,
    );

    await expectLater(
      controller().deleteMessage(state().messages.single),
      throwsA(isA<ApiException>()),
    );
    expect(state().messages.single.id, 'a');
  });

  test('a message the server has not seen cannot be deleted', () async {
    await joined();
    await controller().deleteMessage(RoomMessage.optimistic(content: 'mine'));

    expect(repo.calls.where((c) => c.startsWith('delete message')), isEmpty);
  });

  test('presence for this room sets the online count', () async {
    await joined();
    socket.fire('circle_presence_update', {
      'id': 'r1',
      'allUsers': [1, 2, 3],
    });
    socket.fire('circle_presence_update', {
      'id': 'other',
      'allUsers': [1],
    });
    expect(state().onlineCount, 3);
  });

  test('a disconnect blocks sending until the rejoin is acked', () async {
    await joined();
    socket.serverDisconnect();
    expect(state().isJoined, isFalse);
    expect(controller().send('lost?'), isFalse);

    socket.serverConnect();
    socket.fire('join_room_success', {'room_id': 'r1'});
    expect(state().isJoined, isTrue);
  });

  test('closing the room emits leave_room and removes the listeners', () async {
    await joined();
    container.dispose();
    expect(socket.emitted.last.$1, 'leave_room');
    expect(socket.listenerCount('send_message_to_room'), 0);
    expect(socket.listenerCount('connect'), 0);
  });
}
