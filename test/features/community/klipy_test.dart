import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/data/klipy_repository.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/providers/chat_room_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import 'fake_repository.dart';
import 'fake_room_socket.dart';

/// One result as KLIPY returns it.
Map<String, Object?> klipyResult(String slug, {bool withFile = true}) => {
  'id': 1,
  'slug': slug,
  'title': 'Happy $slug',
  if (withFile)
    'file': {
      'hd': {
        'gif': {'url': 'https://static.klipy.com/$slug/hd.gif', 'width': 640, 'height': 360},
      },
      'md': {
        'gif': {'url': 'https://static.klipy.com/$slug/md.gif', 'width': 320, 'height': 180},
        'webp': {'url': 'https://static.klipy.com/$slug/md.webp', 'width': 320, 'height': 180},
      },
      'sm': {
        'webp': {'url': 'https://static1.klipy.com/$slug/sm.webp', 'width': 160, 'height': 90},
      },
    },
};

const gif = KlipyItem(
  kind: KlipyKind.gif,
  slug: 'dance',
  url: 'https://static.klipy.com/dance/md.webp',
  previewUrl: 'https://static1.klipy.com/dance/sm.webp',
  width: 320,
  height: 180,
  title: 'Happy dance',
);

void main() {
  group('KlipyItem', () {
    test('uses md WebP for the message and sm for the grid', () {
      final item = KlipyItem.fromJson(klipyResult('a'), KlipyKind.gif)!;
      expect(item.url, 'https://static.klipy.com/a/md.webp');
      expect(item.previewUrl, 'https://static1.klipy.com/a/sm.webp');
      expect((item.width, item.height), (320, 180));
      expect(item.title, 'Happy a');
    });

    test('skips results with nothing to show, like ads', () {
      expect(KlipyItem.fromJson(klipyResult('ad', withFile: false), KlipyKind.gif), isNull);
      expect(
        KlipyItem.fromJson({
          'slug': 'x',
          'file': {
            'md': {'mp4': {}},
          },
        }, KlipyKind.gif),
        isNull,
      );
    });

    test('round-trips through the message attachment', () {
      final back = KlipyItem.fromAttachment(gif.toAttachment())!;
      expect(back.toAttachment(), gif.toAttachment());
      expect(gif.toAttachment()['provider'], 'klipy');
      expect(KlipyItem.fromAttachment({'provider': 'giphy'}), isNull);
      expect(KlipyItem.fromAttachment(null), isNull);
    });

    test('RoomMessage reads it; previews and quotes say GIF / Sticker', () {
      final m = RoomMessage.fromJson({
        'id': 'm1',
        'content': 'GIF',
        'attachment': {...gif.toAttachment(), 'kind': 'sticker'},
      });
      expect(m.attachment?.kind, KlipyKind.sticker);
      expect(m.preview, 'Sticker');
    });
  });

  group('KlipyRepository', () {
    late FakeHttp http;
    KlipyRepository repo({String key = 'k123'}) =>
        KlipyRepository(http.dio(), appKey: key, customerId: () => 'user-1');

    setUp(() {
      http = FakeHttp({
        'GET api.klipy.com/api/v1/k123/gifs/trending': reply({
          'result': true,
          'data': {
            'data': [klipyResult('a'), klipyResult('ad', withFile: false), klipyResult('b')],
            'current_page': 1,
            'per_page': 24,
            'has_next': true,
          },
        }),
        'GET api.klipy.com/api/v1/k123/stickers/search': reply({
          'result': true,
          'data': {'data': <Object>[], 'has_next': false},
        }),
        'GET api.klipy.com/api/v1/k123/gifs/search': reply({'result': false}, status: 500),
        'POST api.klipy.com/api/v1/k123/gifs/share/dance': reply({'result': true}),
      });
    });

    test('trending keeps KLIPY’s order, drops unusable items, reads has_next', () async {
      final page = await repo().browse(KlipyKind.gif);
      expect(page.items.map((i) => i.slug), ['a', 'b']);
      expect(page.hasNext, isTrue);
      final q = http.requests.single.uri.queryParameters;
      expect(q['content_filter'], 'medium');
      expect(q['customer_id'], 'user-1');
      expect(q['page'], '1');
      expect(q.containsKey('q'), isFalse);
    });

    test('a query searches, per kind', () async {
      final page = await repo().browse(KlipyKind.sticker, query: ' fighting ', page: 2);
      expect(page.items, isEmpty);
      expect(page.hasNext, isFalse);
      final uri = http.requests.single.uri;
      expect(uri.path, '/api/v1/k123/stickers/search');
      expect(uri.queryParameters['q'], 'fighting');
      expect(uri.queryParameters['page'], '2');
    });

    test('a server error or no key becomes a KlipyException', () async {
      await expectLater(repo().browse(KlipyKind.gif, query: 'x'), throwsA(isA<KlipyException>()));
      await expectLater(repo(key: '').browse(KlipyKind.gif), throwsA(isA<KlipyException>()));
      expect(repo(key: ' ').isEnabled, isFalse);
    });

    test('a send is reported to KLIPY with the search that found it', () async {
      await repo().registerShare(gif, query: 'happy');
      final req = http.requests.single;
      expect(req.method, 'POST');
      expect(req.data, {'customer_id': 'user-1', 'q': 'happy'});
    });

    test('a failed share report is swallowed', () async {
      http.routes.clear();
      await repo().registerShare(gif);
    });
  });

  group('ChatRoomController.sendKlipy', () {
    const args = (roomId: 'r1', roomName: 'BTS Army');
    const me = AppUser(id: 'me', email: 'me@x.y', username: 'me', name: 'Me');

    late FakeRoomSocket socket;
    late FakeHttp http;
    late ProviderContainer container;

    ChatRoomState state() => container.read(chatRoomControllerProvider(args));
    ChatRoomController controller() => container.read(chatRoomControllerProvider(args).notifier);

    setUp(() async {
      final repo = FakeRepository();
      socket = FakeRoomSocket(connected: true);
      http = FakeHttp({
        'POST api.klipy.com/api/v1/k/gifs/share/dance': reply({'result': true}),
      });
      container = ProviderContainer(
        overrides: [
          communityRepositoryProvider.overrideWithValue(repo),
          ensureRoomSocketProvider.overrideWithValue(() async => socket),
          currentUserProvider.overrideWithValue(me),
          klipyRepositoryProvider.overrideWithValue(
            KlipyRepository(http.dio(), appKey: 'k', customerId: () => 'me'),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(chatRoomControllerProvider(args), (_, _) {});
      repo.history.complete(const []);
      await Future<void>.delayed(Duration.zero);
    });

    test('shows it at once, emits it with the attachment, tells KLIPY', () async {
      socket.fire('join_room_success', {'room_id': 'r1'});
      expect(controller().sendKlipy(gif, query: 'happy'), isTrue);

      final bubble = state().messages.single;
      expect(bubble.isOptimistic, isTrue);
      expect(bubble.attachment?.slug, 'dance');

      final (event, data) = socket.emitted.last;
      expect(event, 'send_message_to_room');
      expect(data, containsPair('message', 'GIF'));
      expect((data! as Map)['attachment'], gif.toAttachment());

      await pumpEventQueue();
      expect(http.requests.single.uri.path, '/api/v1/k/gifs/share/dance');
    });

    test('not joined: sends nothing', () {
      expect(controller().sendKlipy(gif), isFalse);
      expect(state().messages, isEmpty);
      expect(socket.emitted.where((e) => e.$1 == 'send_message_to_room'), isEmpty);
    });
  });
}
