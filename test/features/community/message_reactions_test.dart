import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/chat_limits.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/providers/chat_room_controller.dart';
import 'package:chumme/features/community/widgets/reaction_emoji.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_repository.dart';
import 'fake_room_socket.dart';

Map<String, List<String>> shape(List<MessageReaction> reactions) => {
  for (final r in reactions) r.emoji: r.userIds,
};

void main() {
  group('MessageReaction.listFromJson', () {
    test('reads REST rows, one per reaction, in first-seen order', () {
      final reactions = MessageReaction.listFromJson([
        {
          'emoji': '🔥',
          'userId': 'a',
          'user': {'id': 'a'},
        },
        {'emoji': '❤️', 'userId': 'b'},
        {
          'emoji': '🔥',
          'user': {'id': 'b'},
        },
        {'emoji': '🔥', 'userId': 'a'},
      ]);
      expect(shape(reactions), {
        '🔥': ['a', 'b'],
        '❤️': ['b'],
      });
      expect(reactions.first.count, 2);
    });

    test('reads the socket summary shape', () {
      final reactions = MessageReaction.listFromJson([
        {
          'emoji': '😂',
          'count': 2,
          'userIds': ['a', 'b'],
        },
      ]);
      expect(shape(reactions), {
        '😂': ['a', 'b'],
      });
    });

    test('ignores junk and missing values', () {
      expect(MessageReaction.listFromJson(null), isEmpty);
      expect(
        MessageReaction.listFromJson([
          1,
          'x',
          {'emoji': ''},
          {'emoji': '🔥'},
        ]),
        isEmpty,
      );
    });

    test('RoomMessage.fromJson carries them', () {
      final m = RoomMessage.fromJson({
        'id': 'm1',
        'content': 'hi',
        'reactions': [
          {'emoji': '👏', 'userId': 'u1'},
        ],
      });
      expect(shape(m.reactions), {
        '👏': ['u1'],
      });
    });
  });

  test('every quick reaction has an animation, with or without VS-16', () {
    for (final emoji in quickReactions) {
      expect(ReactionEmoji.animationFor(emoji), isNotNull, reason: emoji);
    }
    expect(ReactionEmoji.animationFor('❤'), isNotNull);
    expect(ReactionEmoji.animationFor('x'), isNull);
  });

  group('MessageReaction.toggled', () {
    const fire = MessageReaction(emoji: '🔥', userIds: ['a']);

    test('adds a new emoji at the end', () {
      expect(shape(MessageReaction.toggled([fire], '❤️', 'me')), {
        '🔥': ['a'],
        '❤️': ['me'],
      });
    });

    test('joins an existing emoji, then leaves it', () {
      final joined = MessageReaction.toggled([fire], '🔥', 'me');
      expect(shape(joined), {
        '🔥': ['a', 'me'],
      });
      expect(shape(MessageReaction.toggled(joined, '🔥', 'me')), {
        '🔥': ['a'],
      });
    });

    test('drops an emoji nobody holds any more', () {
      expect(MessageReaction.toggled([fire], '🔥', 'a'), isEmpty);
    });
  });

  group('ChatRoomController.toggleReaction', () {
    const args = (roomId: 'r1', roomName: 'BTS Army');
    const me = AppUser(id: 'me', email: 'me@x.y', username: 'me', name: 'Me');

    late FakeRepository repo;
    late FakeRoomSocket socket;
    late ProviderContainer container;

    ChatRoomState state() => container.read(chatRoomControllerProvider(args));
    ChatRoomController controller() => container.read(chatRoomControllerProvider(args).notifier);
    Future<void> settle() => Future<void>.delayed(Duration.zero);
    RoomMessage message() => state().messages.single;

    setUp(() async {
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
      repo.history.complete([
        RoomMessage(
          id: 'm1',
          content: 'hello',
          createdAt: DateTime(2026),
          authorId: 'u2',
          reactions: const [
            MessageReaction(emoji: '🔥', userIds: ['u2']),
          ],
        ),
      ]);
      await settle();
      socket.fire('join_room_success', {'room_id': 'r1'});
    });

    test('shows the change at once and emits it', () {
      expect(controller().toggleReaction(message(), '🔥'), isNull);
      expect(shape(message().reactions), {
        '🔥': ['u2', 'me'],
      });
      final (event, data) = socket.emitted.last;
      expect(event, 'toggle_message_reaction');
      expect(data, {'room_id': 'r1', 'messageId': 'm1', 'emoji': '🔥'});
    });

    test("the room's broadcast replaces the list", () {
      socket.fire('message_reaction_updated', {
        'room_id': 'r1',
        'messageId': 'm1',
        'reactions': [
          {
            'emoji': '😂',
            'count': 1,
            'userIds': ['u3'],
          },
        ],
      });
      expect(shape(message().reactions), {
        '😂': ['u3'],
      });
    });

    test("ignores another room's broadcast", () {
      socket.fire('message_reaction_updated', {
        'room_id': 'other',
        'messageId': 'm1',
        'reactions': <Object>[],
      });
      expect(message().reactions, hasLength(1));
    });

    test('a refusal rolls back and reports why', () {
      socket.ackReplies['toggle_message_reaction'] = (_) => {
        'ok': false,
        'message': 'This message has too many reactions',
      };
      String? reason;
      controller().toggleReaction(message(), '❤️', onRefused: (r) => reason = r);
      expect(reason, 'This message has too many reactions');
      expect(shape(message().reactions), {
        '🔥': ['u2'],
      });
    });

    test('stops at the per-person limit without asking the server', () {
      for (final e in ['❤️', '😂', '👏']) {
        controller().toggleReaction(message(), e);
      }
      final sent = socket.emitted.length;
      expect(controller().toggleReaction(message(), '😮'), contains('up to 3'));
      expect(socket.emitted.length, sent);
      // Taking one off is still fine.
      expect(controller().toggleReaction(message(), '❤️'), isNull);
    });

    test('offline: refuses with a reason and changes nothing', () {
      socket.serverDisconnect();
      expect(controller().toggleReaction(message(), '🔥'), contains('offline'));
      expect(shape(message().reactions), {
        '🔥': ['u2'],
      });
    });
  });
}
