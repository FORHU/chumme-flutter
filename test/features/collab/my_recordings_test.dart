import 'dart:async';
import 'dart:convert';

import 'package:chumme/app/router.dart';
import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/toast.dart';
import 'package:chumme/ds/widgets/widgets.dart';
import 'package:chumme/features/collab/data/music_records.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
import 'package:chumme/features/collab/providers/player_controller.dart';
import 'package:chumme/features/collab/screens/my_recordings_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'collab_screens_test.dart' show screenTest;
import 'fakes.dart';

class FakeMusicRecordsRepository extends MusicRecordsRepository {
  FakeMusicRecordsRepository() : super(Dio());

  final calls = <String>[];
  Future<List<MusicRecording>> Function() onList = () async => const [];
  Future<void> Function(String id) onDelete = (_) async {};

  @override
  Future<List<MusicRecording>> myRecordings(String userId, {int limit = 50}) {
    calls.add('list $userId');
    return onList();
  }

  @override
  Future<void> delete(String id) {
    calls.add('delete $id');
    return onDelete(id);
  }
}

MusicRecording recording(String id, {String? title, String? url = 'default', double? seconds}) =>
    MusicRecording(
      id: id,
      title: title ?? 'Song $id',
      artist: 'Artist $id',
      audioUrl: url == 'default' ? 'https://cdn.test/rec-$id.m4a' : url,
      durationSeconds: seconds ?? 65,
      createdAt: DateTime.now().subtract(const Duration(hours: 1)),
    );

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.respond);

  final ResponseBody Function(RequestOptions options) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  const me = AppUser(id: 'me', email: 'me@x.y', username: 'mina', name: 'Mina');

  group('MusicRecording.fromJson', () {
    test('reads the song, the file and the length', () {
      final r = MusicRecording.fromJson({
        'id': 'r1',
        'musicId': 'm1',
        'recordDuration': 42.5,
        'duration': 10,
        'createdAt': '2026-10-01T10:00:00Z',
        'file': {'id': 'f1', 'fileUrl': 'cdn.test/rec.m4a'},
        'music': {
          'id': 'm1',
          'title': 'Butter',
          'thumbnailUrl': 'cdn.test/butter.jpg',
          'musicArtist': {'name': 'BTS'},
        },
      })!;

      expect(r.id, 'r1');
      expect(r.musicId, 'm1');
      expect(r.title, 'Butter');
      expect(r.artist, 'BTS');
      expect(r.coverUrl, 'https://cdn.test/butter.jpg');
      expect(r.audioUrl, 'https://cdn.test/rec.m4a', reason: 'stored without a scheme');
      expect(r.durationSeconds, 42.5, reason: 'recordDuration wins over duration');
      expect(r.createdAt, DateTime.utc(2026, 10, 1, 10));
    });

    test('falls back to recordingUrl, and to placeholders without a song', () {
      final r = MusicRecording.fromJson({'id': 'r2', 'recordingUrl': 'https://x.test/a.m4a'})!;
      expect(r.audioUrl, 'https://x.test/a.m4a');
      expect(r.title, 'Unknown Song');
      expect(r.artist, 'Unknown Artist');
      expect(r.durationSeconds, isNull);
    });

    test('a record without an id is skipped', () {
      expect(MusicRecording.fromJson({'title': 'x'}), isNull);
    });
  });

  group('MusicRecordsRepository', () {
    late _StubAdapter api;
    late MusicRecordsRepository repo;

    setUp(() {
      api = _StubAdapter(
        (o) => ResponseBody.fromString(
          jsonEncode(
            o.method == 'GET'
                ? {
                    'data': [
                      {'id': 'old', 'createdAt': '2026-01-01T00:00:00Z'},
                      {'id': 'undated'},
                      {'id': 'new', 'createdAt': '2026-09-01T00:00:00Z'},
                    ],
                  }
                : {'message': 'deleted'},
          ),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      );
      repo = MusicRecordsRepository(
        Dio(BaseOptions(baseUrl: 'https://api.test'))..httpClientAdapter = api,
      );
    });

    test('asks for 50 of the user’s album, newest first', () async {
      final list = await repo.myRecordings('u1');
      expect(api.requests.single.path, '/api/v1/music-records/album/u1');
      expect(api.requests.single.queryParameters, {'limit': 50});
      expect(list.map((r) => r.id), ['new', 'old', 'undated']);
    });

    test('deletes by id', () async {
      await repo.delete('r9');
      expect(api.requests.single.method, 'DELETE');
      expect(api.requests.single.path, '/api/v1/music-records/r9');
    });
  });

  test('formatRecordingDate counts days, then weeks, then shows the date', () {
    final now = DateTime(2026, 10, 16, 12);
    String ago(Duration d) => formatRecordingDate(now.subtract(d), now);

    expect(ago(const Duration(hours: 3)), 'Today');
    expect(ago(const Duration(hours: 30)), 'Yesterday');
    expect(ago(const Duration(days: 3)), '3 days ago');
    expect(ago(const Duration(days: 8)), '1 week ago');
    expect(ago(const Duration(days: 20)), '2 weeks ago');
    expect(formatRecordingDate(DateTime(2026, 3, 4), now), 'Mar 4');
    expect(formatRecordingDate(DateTime(2025, 12, 24), now), 'Dec 24, 2025');
  });

  group('My Recordings screen', () {
    late FakeMusicRecordsRepository records;
    late FakeAudioEngine engine;
    late FakeAudioEngine musicEngine;
    late List<String> clipboard;

    void setUpFakes() {
      records = FakeMusicRecordsRepository();
      engine = FakeAudioEngine();
      musicEngine = FakeAudioEngine();
      clipboard = [];
    }

    Future<void> pumpScreen(WidgetTester tester, {Brightness brightness = Brightness.dark}) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        if (call.method == 'Clipboard.setData') {
          clipboard.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('root')),
          ),
          GoRoute(path: Routes.myRecordings, builder: (_, _) => const MyRecordingsScreen()),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            musicRecordsRepositoryProvider.overrideWithValue(records),
            recordingPlayerProvider.overrideWithValue(engine),
            audioEngineProvider.overrideWithValue(musicEngine),
            playerSessionStoreProvider.overrideWithValue(InMemoryPlayerSessionStore()),
            likedSongsStoreProvider.overrideWithValue(InMemoryLikedSongsStore()),
            currentUserProvider.overrideWithValue(me),
          ],
          child: MaterialApp.router(
            theme: buildChummeTheme(brightness: brightness),
            routerConfig: router,
          ),
        ),
      );
      unawaited(router.push(Routes.myRecordings));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    screenTest('lists your recordings with their length and age', (tester) async {
      setUpFakes();
      records.onList = () async => [recording('1', title: 'Butter', seconds: 125)];
      await pumpScreen(tester);

      expect(records.calls, ['list me']);
      expect(find.text('My Recordings'), findsOneWidget);
      expect(find.text('Butter'), findsOneWidget);
      expect(find.text('Artist 1'), findsOneWidget);
      expect(find.text('2:05  ·  Today'), findsOneWidget);
      expect(find.bySemanticsLabel('Butter by Artist 1, 2:05, Today'), findsOneWidget);
    });

    screenTest('light mode: no text is white, so none blends into the page', (tester) async {
      setUpFakes();
      records.onList = () async => [recording('1', title: 'Butter', seconds: 125)];
      await pumpScreen(tester, brightness: Brightness.light);

      final c = ChummeTheme.light.colors;
      Color? colorOf(String text) => tester.widget<Text>(find.text(text)).style?.color;
      expect(colorOf('Artist 1'), c.textMuted);
      expect(colorOf('2:05  ·  Today'), c.textMuted);
      expect(
        tester
            .widget<Material>(
              find.ancestor(of: find.text('Butter'), matching: find.byType(Material)).first,
            )
            .color,
        c.surfaceCard,
      );
    });

    screenTest('says so while loading, and when there is nothing yet', (tester) async {
      setUpFakes();
      final gate = Completer<List<MusicRecording>>();
      records.onList = () => gate.future;
      await pumpScreen(tester);
      expect(find.byType(ChummeListSkeleton), findsOneWidget);

      gate.complete(const []);
      await tester.pump();
      expect(find.text('No Recordings Yet'), findsOneWidget);
      expect(find.text('Start recording your favorite songs!'), findsOneWidget);
    });

    screenTest('a failed load says why and retries', (tester) async {
      setUpFakes();
      records.onList = () async =>
          throw ApiException(message: 'You are offline', kind: ApiErrorKind.network);
      await pumpScreen(tester);

      expect(find.text('You are offline'), findsOneWidget);
      expect(find.text('No Recordings Yet'), findsNothing, reason: 'it may not be empty');

      records.onList = () async => [recording('1')];
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Song 1'), findsOneWidget);
      expect(find.text('You are offline'), findsNothing);
    });

    screenTest('play loads the take, opens the seek bar, and pauses on a second tap', (
      tester,
    ) async {
      setUpFakes();
      records.onList = () async => [recording('1'), recording('2')];
      await pumpScreen(tester);
      expect(find.byType(Slider), findsNothing, reason: 'no bar until something plays');

      await tester.tap(find.bySemanticsLabel('Play Song 1'));
      await tester.pump();
      expect(engine.log, ['load https://cdn.test/rec-1.m4a', 'play']);
      expect(find.byType(Slider), findsOneWidget);
      expect(find.bySemanticsLabel('Pause Song 1'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Pause Song 1'));
      await tester.pump();
      expect(engine.log.last, 'pause');
      expect(find.bySemanticsLabel('Play Song 1'), findsOneWidget);
    });

    screenTest('starting another recording stops the first', (tester) async {
      setUpFakes();
      records.onList = () async => [recording('1'), recording('2')];
      await pumpScreen(tester);

      await tester.tap(find.bySemanticsLabel('Play Song 1'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Play Song 2'));
      await tester.pump();

      expect(engine.log, [
        'load https://cdn.test/rec-1.m4a',
        'play',
        'pause',
        'load https://cdn.test/rec-2.m4a',
        'play',
      ]);
      expect(find.byType(Slider), findsOneWidget, reason: 'only on the one playing');
      expect(find.bySemanticsLabel('Play Song 1'), findsOneWidget);
      expect(find.bySemanticsLabel('Pause Song 2'), findsOneWidget);
    });

    screenTest('a take that played to the end replays from the top', (tester) async {
      setUpFakes();
      records.onList = () async => [recording('1', seconds: 10)];
      engine.loads = (_) async => const Duration(seconds: 10);
      await pumpScreen(tester);

      await tester.tap(find.bySemanticsLabel('Play Song 1'));
      await tester.pump();
      engine
        ..tick(const Duration(seconds: 10))
        ..finish();
      await tester.pump();
      expect(find.bySemanticsLabel('Play Song 1'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Play Song 1'));
      await tester.pump();
      expect(engine.log.sublist(2), ['seek 0', 'play']);
    });

    screenTest('a recording without a file says so instead of playing', (tester) async {
      setUpFakes();
      records.onList = () async => [recording('1', url: null)];
      await pumpScreen(tester);

      await tester.tap(find.bySemanticsLabel('Play Song 1'));
      await tester.pump();
      expect(find.text('No recording URL available'), findsOneWidget);
      expect(engine.log, isEmpty);
    });

    screenTest('delete stops the take, drops the row, and deletes after the Undo window', (
      tester,
    ) async {
      setUpFakes();
      records.onList = () async => [recording('1'), recording('2')];
      await pumpScreen(tester);
      await tester.tap(find.bySemanticsLabel('Play Song 1'));
      await tester.pump();

      await tester.tap(find.bySemanticsLabel('Delete Song 1'));
      await tester.pump();
      expect(engine.log.last, 'pause');
      expect(find.text('Song 1'), findsNothing);
      expect(find.text('Song 2'), findsOneWidget);
      expect(find.text('Recording deleted'), findsOneWidget);
      expect(records.calls, ['list me'], reason: 'nothing sent while Undo is on offer');

      await tester.pump(undoWindow);
      expect(records.calls, ['list me', 'delete 1']);
    });

    screenTest('Undo brings the recording back and sends nothing', (tester) async {
      setUpFakes();
      records.onList = () async => [recording('1'), recording('2')];
      await pumpScreen(tester);

      await tester.tap(find.bySemanticsLabel('Delete Song 1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300)); // the toast slides in
      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(find.text('Song 1'), findsOneWidget);

      await tester.pump(undoWindow);
      expect(records.calls, ['list me']);
      expect(
        tester.getTopLeft(find.text('Song 1')).dy,
        lessThan(tester.getTopLeft(find.text('Song 2')).dy),
        reason: 'back in its place',
      );
    });

    screenTest('a refused delete brings the row back and says why', (tester) async {
      setUpFakes();
      records.onList = () async => [recording('1')];
      records.onDelete = (_) async =>
          throw ApiException(message: 'Not allowed', kind: ApiErrorKind.server);
      await pumpScreen(tester);

      await tester.tap(find.bySemanticsLabel('Delete Song 1'));
      await tester.pump();
      await tester.pump(undoWindow);
      await tester.pump();

      expect(find.text('Song 1'), findsOneWidget);
      expect(find.text('Not allowed'), findsOneWidget);
    });

    screenTest('long-press offers a share link and delete', (tester) async {
      setUpFakes();
      records.onList = () async => [recording('1', title: 'Butter')];
      await pumpScreen(tester);

      await tester.longPress(find.text('Butter'));
      await tester.pumpAndSettle();
      expect(find.text('Copy share link'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);

      await tester.tap(find.text('Copy share link'));
      await tester.pumpAndSettle();
      expect(clipboard, [
        'Check out my recording of "Butter" on Chumme! https://cdn.test/rec-1.m4a',
      ]);
      expect(find.text('Link copied. Paste it anywhere to share.'), findsOneWidget);
    });

    screenTest('back returns to where you came from', (tester) async {
      setUpFakes();
      await pumpScreen(tester);

      await tester.tap(find.bySemanticsLabel('Go back'));
      await tester.pumpAndSettle();
      expect(find.text('root'), findsOneWidget);
    });
  });
}
