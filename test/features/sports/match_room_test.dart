import 'package:chumme/core/files/file_upload_repository.dart';
import 'package:chumme/core/storage/storage_keys.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/providers/voice_recording.dart';
import 'package:chumme/features/sports/data/match_rows.dart';
import 'package:chumme/features/sports/data/sport_message.dart';
import 'package:chumme/features/sports/data/sports_repository.dart';
import 'package:chumme/features/sports/providers/match_room_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_http.dart';
import '../community/fake_room_socket.dart';
import '../community/fake_voice_recorder.dart';
import 'fake_sports_repository.dart';

void main() {
  group('buildMatchRows', () {
    // Newest first, as the server sends them.
    List<String> keys(List<SportMessage> newestFirst, String? mine) =>
        buildMatchRows(newestFirst, mine).map((r) => r.key).toList();

    test('each column packs on its own; yours is the right one', () {
      final messages = [
        sportMsg('a3', team: 'bologna', minute: 4),
        sportMsg('n2', team: 'napoli', minute: 3),
        sportMsg('a2', team: 'bologna', minute: 2),
        sportMsg('a1', team: 'bologna', minute: 1),
      ];
      // A Napoli fan: Napoli right, Bologna left. Three Bologna messages
      // beside one Napoli one leave no holes in the Bologna column.
      expect(keys(messages, 'napoli'), ['a3|-', 'a2|-', 'a1|n2']);
      // The same room for a Bologna fan is the mirror image.
      expect(keys(messages, 'bologna'), ['-|a3', '-|a2', 'n2|a1']);
    });

    test('a bot message restarts the pairing and spans the width', () {
      final rows = buildMatchRows([
        sportMsg('n2', team: 'napoli', minute: 3),
        sportMsg('goal', system: 'GOAL — 1-0 34\'', minute: 2),
        sportMsg('a1', team: 'bologna', minute: 1),
      ], 'napoli');
      expect(rows.map((r) => r.key), ['-|n2', 'goal', 'a1|-']);
      expect((rows[1] as MatchSystemRow).message.content, 'GOAL — 1-0 34\'');
    });

    test('a new message changes only the newest row', () {
      final before = [sportMsg('n1', team: 'napoli'), sportMsg('a1', team: 'bologna')];
      final after = [sportMsg('n2', team: 'napoli', minute: 5), ...before];
      expect(keys(before, 'napoli'), ['a1|n1']);
      expect(keys(after, 'napoli'), ['-|n2', 'a1|n1']);
    });
  });

  test('a message reads its voice note, and the bot has no side', () {
    final voice = SportMessage.fromJson({
      'id': 'm1',
      'sportEventId': 'ev1',
      'sportTeamId': 'napoli',
      'isSystem': false,
      'createdAt': '2026-10-23T20:00:00Z',
      'author': {'id': 'u1', 'username': '', 'name': 'Ciro', 'avatar': null},
      'voiceMessage': {
        'id': 'v1',
        'fileUrl': 'https://cdn.test/v1.m4a',
        'metaData': {
          'duration': 3,
          'waveform': [0.1, 0.9],
        },
      },
    });
    expect(voice.isVoice, isTrue);
    expect(voice.voiceNote?.duration, 3);
    expect(voice.author?.displayName, 'Ciro'); // empty username falls back

    final bot = SportMessage.fromJson({
      'id': 'm2',
      'sportEventId': 'ev1',
      'sportTeamId': null,
      'isSystem': true,
      'content': 'Kick off — Napoli vs Bologna',
      'createdAt': '2026-10-23T19:00:00Z',
      'voiceMessage': null,
    });
    expect(bot.isSystem, isTrue);
    expect(bot.sportTeamId, isNull);
    expect(bot.isVoice, isFalse);
  });

  test('history pages read items, hasMore and the cursor', () async {
    final adapter = FakeHttp({
      'GET /api/v1/sports/fixtures/ev1/messages': reply({
        'success': true,
        'items': [
          {'id': 'm2', 'sportEventId': 'ev1', 'isSystem': true, 'content': 'Half time — 1-0'},
        ],
        'hasMore': true,
        'nextCursor': 'm2',
      }),
    });
    final page = await SportsRepository(adapter.dio())
        .matchMessages('ev1', limit: 50, before: 'm9');
    expect(page.items.single.content, 'Half time — 1-0');
    expect(page.hasMore, isTrue);
    expect(page.nextCursor, 'm2');
    expect(adapter.requests.single.queryParameters, {'limit': 50, 'before': 'm9'});
  });

  group('MatchRoomController', () {
    late FakeSportsRepository repo;
    late FakeRoomSocket socket;
    late FakeFileUploadRepository uploads;
    late ProviderContainer container;

    MatchRoomState state() => container.read(matchRoomControllerProvider('ev1'));
    MatchRoomController controller() => container.read(matchRoomControllerProvider('ev1').notifier);
    Future<void> settle() => Future<void>.delayed(Duration.zero);

    setUp(() async {
      repo = FakeSportsRepository()..fixtureList = [fixture()];
      socket = FakeRoomSocket(connected: true);
      uploads = FakeFileUploadRepository();
      container = ProviderContainer(
        overrides: [
          sportsRepositoryProvider.overrideWithValue(repo),
          ensureRoomSocketProvider.overrideWithValue(() async => socket),
          fileUploadRepositoryProvider.overrideWithValue(uploads),
        ],
      );
      addTearDown(container.dispose);
    });

    /// Opens the room, as the screen does, and lets history and the socket
    /// settle. Set [repo] up first.
    Future<void> open() async {
      container.listen(matchRoomControllerProvider('ev1'), (_, _) {});
      await settle();
      await settle();
    }

    /// The last thing emitted, as (event, payload). Compared apart: a record
    /// holding a Map compares the Map by identity.
    void expectLastEmit(String event, Object payload) {
      expect(socket.emitted.last.$1, event);
      expect(socket.emitted.last.$2, payload);
    }

    test('loads history, then listens and joins the fixture', () async {
      repo.latest = (items: [sportMsg('a1', team: 'bologna')], hasMore: false, nextCursor: null);
      await open();

      expect(state().isLoading, isFalse);
      expect(state().messages.map((m) => m.id), ['a1']);
      expect(socket.log.first, startsWith('on '), reason: 'listeners before the join');
      expectLastEmit('sport_join', {'eventId': 'ev1'});
    });

    test('live messages go on top once; other fixtures are ignored', () async {
      await open();
      final json = {'id': 'n1', 'sportEventId': 'ev1', 'sportTeamId': 'napoli'};
      socket
        ..fire('sport_message', json)
        ..fire('sport_message', json) // the sender's own echo, twice
        ..fire('sport_message', {'id': 'x', 'sportEventId': 'other'});
      expect(state().messages.map((m) => m.id), ['n1']);
    });

    test('a reconnect rejoins; leaving emits sport_leave', () async {
      await open();
      socket.serverDisconnect();
      expect(state().isConnected, isFalse);
      socket.serverConnect();
      expect(state().isConnected, isTrue);
      expect(socket.emitted.where((e) => e.$1 == 'sport_join'), hasLength(2));

      container.dispose();
      expectLastEmit('sport_leave', {'eventId': 'ev1'});
      expect(socket.listenerCount('sport_message'), 0);
    });

    test('pages back from the cursor', () async {
      repo
        ..latest = (
          items: [sportMsg('m2', team: 'napoli', minute: 2)],
          hasMore: true,
          nextCursor: 'm2',
        )
        ..older['m2'] = (
          items: [sportMsg('m1', team: 'bologna', minute: 1)],
          hasMore: false,
          nextCursor: null,
        );
      await open();
      await controller().loadMore();

      expect(state().messages.map((m) => m.id), ['m2', 'm1']);
      expect(state().hasMore, isFalse);
      await controller().loadMore(); // nothing further back
      expect(repo.messageCalls, ['latest', 'm2']);
    });

    test('a goal on the board brings in the bot’s post, which the socket never sends', () async {
      repo.latest = (
        items: [sportMsg('n1', team: 'napoli', minute: 1)],
        hasMore: false,
        nextCursor: null,
      );
      await open();
      await container.read(matchFixtureProvider('ev1').future);

      // The poller writes the post; the next board read sees the goal.
      repo
        ..latest = (
          items: [
            sportMsg('goal', system: 'GOAL — 1-0 34\'', minute: 2),
            sportMsg('n1', team: 'napoli', minute: 1),
          ],
          hasMore: false,
          nextCursor: null,
        )
        ..fixtureList = [fixture(home: 1)];
      container.invalidate(matchFixtureProvider('ev1'));
      await container.read(matchFixtureProvider('ev1').future);
      await settle();

      expect(state().messages.map((m) => m.id), ['goal', 'n1']);
      expect(state().messages.first.isSystem, isTrue);
    });

    test('a voice note uploads as a recording, then goes out for your side', () async {
      await open();
      const take = VoiceTake(path: '/tmp/voice-1.m4a', duration: 3, waveform: [0.2, 0.8]);

      expect(await controller().sendVoice(take, sportTeamId: 'napoli'), isNull);
      expect(uploads.uploads.single.category, 'recordings');
      expectLastEmit('sport_message', {
        'eventId': 'ev1',
        'sportTeamId': 'napoli',
        'voiceMessageId': 'file-1',
        'duration': 3,
        'waveform': [0.2, 0.8],
      });
    });

    test('a refused message is reported once', () async {
      await open();
      socket.fire('sport_message_failed', {'message': 'That team is not playing in this match'});
      expect(state().sendError, 'That team is not playing in this match');
      controller().clearSendError();
      expect(state().sendError, isNull);
    });
  });

  group('MatchSide', () {
    Future<String?> side(ProviderContainer c, {String? preferred}) =>
        c.read(matchSideProvider((eventId: 'ev1', preferredTeamId: preferred)).future);

    test('the tapped crest wins over a stored side, and is remembered', () async {
      SharedPreferences.setMockInitialValues({StorageKeys.sportsSide('ev1'): 'bologna'});
      final c = ProviderContainer();
      addTearDown(c.dispose);

      expect(await side(c, preferred: 'napoli'), 'napoli');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(StorageKeys.sportsSide('ev1')), 'napoli');
    });

    test('with no tap, the stored side comes back', () async {
      SharedPreferences.setMockInitialValues({StorageKeys.sportsSide('ev1'): 'bologna'});
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(await side(c), 'bologna');
    });

    test('choosing remembers; changing side only clears it on screen', () async {
      SharedPreferences.setMockInitialValues({});
      final c = ProviderContainer();
      addTearDown(c.dispose);
      const args = (eventId: 'ev1', preferredTeamId: null);
      c.listen(matchSideProvider(args), (_, _) {});
      expect(await side(c), isNull);

      await c.read(matchSideProvider(args).notifier).choose('napoli');
      expect(c.read(matchSideProvider(args)).value, 'napoli');
      c.read(matchSideProvider(args).notifier).clear();
      expect(c.read(matchSideProvider(args)).value, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(StorageKeys.sportsSide('ev1')), 'napoli');
    });
  });
}
