import 'dart:async';

import 'package:chumme/ds/debouncer.dart';
import 'package:chumme/app/router.dart';
import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/tokens.dart';
import 'package:chumme/features/collab/data/music_models.dart';
import 'package:chumme/features/collab/data/music_repository.dart';
import 'package:chumme/features/collab/data/studio_repository.dart';
import 'package:chumme/features/collab/providers/library_providers.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
import 'package:chumme/features/collab/providers/player_controller.dart';
import 'package:chumme/features/collab/providers/song_durations.dart';
import 'package:chumme/features/collab/screens/collab_screen.dart';
import 'package:chumme/features/collab/screens/join_room_link_screen.dart';
import 'package:chumme/features/collab/screens/lobby_screen.dart';
import 'package:chumme/features/collab/screens/room_browser_screen.dart';
import 'package:chumme/features/collab/screens/room_overview_screen.dart';
import 'package:chumme/features/collab/screens/shared_song_screen.dart';
import 'package:chumme/features/collab/screens/song_details_screen.dart';
import 'package:chumme/features/collab/screens/song_list_screen.dart';
import 'package:chumme/features/collab/widgets/collab_loading_splash.dart';
import 'package:chumme/features/collab/widgets/mini_player_bar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../community/fake_room_socket.dart';
import 'fakes.dart';

class FakeStudioRepository extends StudioRepository {
  FakeStudioRepository() : super(Dio());

  final calls = <String>[];
  List<StudioMember> members_ = const [];
  List<Studio> rooms = const [];

  /// Thrown by [studios] and [create] when set.
  Object? failure;

  /// Holds [create] open until completed, to see the loading cover.
  Completer<void>? createGate;

  @override
  Future<List<StudioMember>> members(String studioId) async {
    calls.add('members $studioId');
    return members_;
  }

  @override
  Future<List<Studio>> studios() async {
    calls.add('studios');
    if (failure != null) throw failure!;
    return rooms;
  }

  @override
  Future<Studio> create({required String name, String? keyPassword}) async {
    calls.add('create $name ${keyPassword ?? '-'}');
    await createGate?.future;
    if (failure != null) throw failure!;
    return Studio(id: 'new1', name: name, ownerId: 'me', keyPassword: keyPassword);
  }

  /// Thrown by [join] when set.
  Object? joinFailure;

  /// Holds [join] open until completed, to see the loading cover.
  Completer<void>? joinGate;

  @override
  Future<Studio> join(String studioId, {String? keyPassword}) async {
    calls.add('join $studioId ${keyPassword ?? '-'}');
    await joinGate?.future;
    if (joinFailure != null) throw joinFailure!;
    return Studio(id: studioId, name: 'Room', ownerId: 'x', keyPassword: keyPassword);
  }

  @override
  Future<void> leave(String studioId) async => calls.add('leave $studioId');

  @override
  Future<void> close(String studioId) async => calls.add('close $studioId');
}

/// [testWidgets] on a phone-sized screen with semantics on. Not the default
/// 800x600: the player's cover is as wide as the screen, and a ListView only
/// builds what's near the viewport.
void screenTest(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    tester.view
      ..physicalSize = const Size(400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Disposed here, not in a tearDown: the framework checks before those run.
    final semantics = tester.ensureSemantics();
    try {
      await body(tester);
    } finally {
      semantics.dispose();
    }
  });
}

void main() {
  const me = AppUser(id: 'me', email: 'me@x.y', username: 'mina', name: 'Mina');

  late FakeAudioEngine engine;
  late FakeDurationProbe probe;
  late FakeMusicRepository music;
  late FakeStudioRepository studios;
  late FakeRoomSocket socket;

  /// What the song list stand-in hands back when "pick" is tapped.
  var pickerResult = <Track>[];

  void setUpFakes() {
    pickerResult = [];
    engine = FakeAudioEngine();
    probe = FakeDurationProbe();
    music = FakeMusicRepository();
    studios = FakeStudioRepository();
    socket = FakeRoomSocket(connected: true);
  }

  /// [home] at `/`, with stand-ins for the routes it can push to.
  Future<GoRouter> pump(
    WidgetTester tester,
    Widget home, {
    List<Override> overrides = const [],
    String? initialLocation,
    StudioRepository? studiosRepo,
  }) async {
    final router = GoRouter(
      initialLocation: initialLocation ?? '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('root')),
        ),
        GoRoute(path: '/start', builder: (_, _) => home),
        GoRoute(
          path: Routes.collabLobby,
          builder: (_, s) => Scaffold(
            body: Text(
              'lobby ${s.uri.queryParameters['songTitle']} ${s.uri.queryParameters['roomId']}',
            ),
          ),
        ),
        GoRoute(
          path: Routes.lyricsRecording,
          builder: (_, s) {
            final q = s.uri.queryParameters;
            return Scaffold(
              body: Text(
                'karaoke ${q['studioId']} ${q['songId'] ?? '-'} ${q['keyPassword'] ?? '-'} '
                '${q['queueSongIds'] ?? '-'}',
              ),
            );
          },
        ),
        GoRoute(
          path: Routes.collabPlaylist,
          builder: (_, _) => const Scaffold(body: Text('library')),
        ),
        GoRoute(
          path: Routes.collabSongList,
          builder: (context, s) => Scaffold(
            body: Column(
              children: [
                Text('song list ${(s.extra as List<Track>?)?.length ?? 0}'),
                TextButton(onPressed: () => context.pop(pickerResult), child: const Text('pick')),
              ],
            ),
          ),
        ),
        GoRoute(
          path: Routes.collabRoomBrowser,
          builder: (_, _) => const Scaffold(body: Text('room browser')),
        ),
        GoRoute(
          path: Routes.collabRoomOverview,
          builder: (_, s) {
            final q = s.uri.queryParameters;
            return Scaffold(
              body: Text(
                'overview ${q['roomId']} ${q['inviteCode']} ${q['roomName']} '
                '${(s.extra as List<Track>?)?.length ?? 0}',
              ),
            );
          },
        ),
        GoRoute(
          path: Routes.collabSongDetails,
          builder: (_, _) => const Scaffold(body: Text('player')),
        ),
        GoRoute(
          path: Routes.collab,
          builder: (_, _) => const Scaffold(body: Text('collab hub')),
        ),
        GoRoute(
          path: Routes.myRecordings,
          builder: (_, _) => const Scaffold(body: Text('my recordings')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioEngineProvider.overrideWithValue(engine),
          playerSessionStoreProvider.overrideWithValue(InMemoryPlayerSessionStore()),
          likedSongsStoreProvider.overrideWithValue(InMemoryLikedSongsStore()),
          durationProbeProvider.overrideWithValue(probe),
          musicRepositoryProvider.overrideWithValue(music),
          studioRepositoryProvider.overrideWithValue(studiosRepo ?? studios),
          studioSocketProvider.overrideWithValue(StudioSocket(() async => socket)),
          currentUserProvider.overrideWithValue(me),
          ...overrides,
        ],
        child: MaterialApp.router(theme: buildChummeTheme(), routerConfig: router),
      ),
    );
    return router;
  }

  /// Opens [home] on top of `/`, so it has somewhere to go back to.
  Future<GoRouter> pumpScreen(
    WidgetTester tester,
    Widget home, {
    List<Override> overrides = const [],
    StudioRepository? studiosRepo,
  }) async {
    final router = await pump(tester, home, overrides: overrides, studiosRepo: studiosRepo);
    unawaitedPush(router, '/start');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    return router;
  }

  group('song list', () {
    final songs = [
      track('1', title: 'Dynamite', artist: 'BTS'),
      track('2', title: 'Butter', artist: 'BTS'),
      track('3', title: 'Hype Boy', artist: 'NewJeans'),
    ];

    List<Override> withSongs() => [songListProvider.overrideWith((ref) async => songs)];

    screenTest('lists the songs with their artist and difficulty', (tester) async {
      setUpFakes();
      await pumpScreen(tester, const SongListScreen(), overrides: withSongs());
      await tester.pump();

      expect(find.text('Pick songs'), findsOneWidget);
      expect(find.text('Dynamite'), findsOneWidget);
      expect(find.text('Hype Boy'), findsOneWidget);
      // No length on record is left out, not shown as 0:00.
      expect(find.text('BTS · Medium'), findsNWidgets(2));
      expect(find.text('NewJeans · Medium'), findsOneWidget);
      // Nothing picked yet, so nothing to add.
      expect(find.text('Pick a song'), findsOneWidget);
    });

    screenTest('reads a missing length from the audio file', (tester) async {
      setUpFakes();
      probe.lengths['https://cdn.test/2.mp3'] = 185.6;
      await pumpScreen(
        tester,
        const SongListScreen(),
        overrides: [
          songListProvider.overrideWith(
            (ref) async => [
              track('1', title: 'Dynamite', seconds: 199),
              track('2', title: 'Butter'),
              track('3', title: 'Hype Boy'),
            ],
          ),
        ],
      );
      await tester.pump();

      expect(find.text('Artist 1 · 3:19 · Medium'), findsOneWidget);
      expect(find.text('Artist 2 · 3:05 · Medium'), findsOneWidget);
      // Its file has no readable length either.
      expect(find.text('Artist 3 · Medium'), findsOneWidget);
      // The server's length is used as is.
      expect(probe.probed, ['https://cdn.test/2.mp3', 'https://cdn.test/3.mp3']);
    });

    screenTest('picking adds numbered chips and says how many it will add', (tester) async {
      setUpFakes();
      await pumpScreen(tester, const SongListScreen(), overrides: withSongs());
      await tester.pump();

      await tester.tap(find.text('Dynamite'));
      await tester.pump();
      expect(find.text('Add 1 song'), findsOneWidget);
      // The chip and the row.
      expect(find.text('Dynamite'), findsNWidgets(2));
      expect(find.text('1'), findsOneWidget);

      await tester.tap(find.text('Butter'));
      await tester.pump();
      expect(find.text('Add 2 songs'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove Dynamite'));
      await tester.pump();
      expect(find.text('Add 1 song'), findsOneWidget);
      expect(find.text('Dynamite'), findsOneWidget);
      // Butter moved up to first.
      expect(find.text('1'), findsOneWidget);
    });

    screenTest('search filters by title or artist, with a no-match state', (tester) async {
      setUpFakes();
      await pumpScreen(tester, const SongListScreen(), overrides: withSongs());
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'newjeans');
      await tester.pump(searchDebounce);
      expect(find.text('Hype Boy'), findsOneWidget);
      expect(find.text('Dynamite'), findsNothing);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump(searchDebounce);
      expect(find.text('No results for “zzz”'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Clear search'));
      await tester.pump();
      expect(find.text('Hype Boy'), findsOneWidget);
      expect(find.text('Dynamite'), findsOneWidget);
    });

    screenTest('a failed load says so and retries', (tester) async {
      setUpFakes();
      var attempts = 0;
      await pumpScreen(
        tester,
        const SongListScreen(),
        overrides: [
          songListProvider.overrideWith((ref) async {
            attempts++;
            if (attempts == 1) {
              throw ApiException(message: 'Server is down', kind: ApiErrorKind.server);
            }
            return songs;
          }),
        ],
      );
      await tester.pump();
      expect(find.text('Something went wrong'), findsOneWidget);
      expect(find.text('Server is down'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Dynamite'), findsOneWidget);
    });

    screenTest('starts from the picks so far, and Add hands them back in order', (tester) async {
      setUpFakes();
      final router = await pump(
        tester,
        SongListScreen(initial: [songs[2]]),
        overrides: withSongs(),
      );
      List<Track>? picked;
      unawaited(router.push<List<Track>>('/start').then((v) => picked = v));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Add 1 song'), findsOneWidget);

      await tester.tap(find.text('Dynamite'));
      await tester.pump();
      await tester.tap(find.text('Add 2 songs'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(picked?.map((t) => t.title), ['Hype Boy', 'Dynamite']);
      expect(find.text('root'), findsOneWidget);
      // Picking only picks: the room hears about it when singing starts.
      expect(socket.emitted, isEmpty);
    });

    screenTest('backing out hands back nothing', (tester) async {
      setUpFakes();
      final router = await pump(
        tester,
        SongListScreen(initial: [songs[0]]),
        overrides: withSongs(),
      );
      var done = false;
      List<Track>? picked;
      unawaited(
        router.push<List<Track>>('/start').then((v) {
          done = true;
          picked = v;
        }),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      await tester.tap(find.text('Butter'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Go back'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(done, isTrue);
      expect(picked, isNull);
    });
  });

  group('player', () {
    screenTest('with nothing playing, offers a way back', (tester) async {
      setUpFakes();
      await pumpScreen(tester, const SongDetailsScreen());
      expect(find.text('Nothing is playing'), findsOneWidget);

      await tester.tap(find.text('Go back'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('root'), findsOneWidget);
    });

    screenTest('shows the song, plays and pauses it, and likes it', (tester) async {
      setUpFakes();
      final a = track('a', title: 'Dynamite', artist: 'BTS');
      final next = track('b', title: 'Butter', artist: 'BTS');
      await pumpScreen(tester, const SongDetailsScreen());
      final container = ProviderScope.containerOf(tester.element(find.byType(SongDetailsScreen)));

      container.read(playerProvider.notifier).setTrack(a, queue: [a, next], playlistName: 'Faves');
      await tester.pump();
      await tester.pump();

      expect(find.text('Dynamite'), findsOneWidget);
      expect(find.text('BTS'), findsOneWidget);
      expect(find.text('Faves'), findsOneWidget);
      expect(find.text('Butter • BTS'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Pause Dynamite'));
      await tester.pump();
      expect(container.read(playerProvider).isPlaying, isFalse);
      expect(find.bySemanticsLabel('Play Dynamite'), findsOneWidget);

      await tester.tap(find.byTooltip('Like song'));
      await tester.pump();
      expect(music.calls, contains('toggleLike a'));
      expect(find.byTooltip('Unlike song'), findsOneWidget);

      await tester.tap(find.byTooltip('Next track'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Butter'), findsWidgets);
      expect(find.text('Queue is empty'), findsOneWidget);
    });

    screenTest('the queue sheet shows what is playing and next, and trims the queue', (
      tester,
    ) async {
      setUpFakes();
      final a = track('a', title: 'Dynamite');
      final b = track('b', title: 'Butter');
      final c = track('c', title: 'Hype Boy');
      await pumpScreen(tester, const SongDetailsScreen());
      final container = ProviderScope.containerOf(tester.element(find.byType(SongDetailsScreen)));
      container.read(playerProvider.notifier).setTrack(a, queue: [a, b, c]);
      await tester.pump();
      await tester.pump();

      await tester.tap(find.byTooltip('Open queue'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Playing'), findsOneWidget);
      expect(find.text('Butter'), findsWidgets);
      expect(find.text('Hype Boy'), findsWidgets);

      await tester.tap(find.byTooltip('Remove Butter from queue'));
      await tester.pump();
      expect(
        [for (final t in container.read(playerProvider).queue) t.id],
        ['b', 'c'],
        reason: 'the row plays out first',
      );
      await tester.pump(ChummeMotion.state * 2);
      await tester.pump();
      expect([for (final t in container.read(playerProvider).queue) t.id], ['c']);

      // The Undo shows inside the sheet, and puts the song back in its place.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect([for (final t in container.read(playerProvider).queue) t.id], ['b', 'c']);
      await tester.pump(ChummeMotion.state * 2); // it grows back in
      await tester.tap(find.byTooltip('Remove Butter from queue'));
      await tester.pump();
      await tester.pump(ChummeMotion.state * 2);

      await tester.tap(find.text('Clear'));
      await tester.pump();
      expect(container.read(playerProvider).queue, isEmpty);
      expect(find.text('Nothing up next'), findsOneWidget);
    });

    screenTest('a track that cannot load can be retried', (tester) async {
      setUpFakes();
      engine.loads = (_) async => throw StateError('offline');
      await pumpScreen(tester, const SongDetailsScreen());
      final container = ProviderScope.containerOf(tester.element(find.byType(SongDetailsScreen)));

      container.read(playerProvider.notifier).setTrack(track('a'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Tap to retry'), findsOneWidget);

      engine.loads = (_) async => const Duration(seconds: 100);
      await tester.tap(find.text('Tap to retry'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Tap to retry'), findsNothing);
      expect(find.text('Loading…'), findsNothing);
    });
  });

  group('mini player', () {
    screenTest('takes no space until something plays, then controls it', (tester) async {
      setUpFakes();
      await pumpScreen(tester, const Scaffold(body: Column(children: [Spacer(), MiniPlayerBar()])));
      expect(find.byType(MiniPlayerBar), findsOneWidget);
      expect(tester.getSize(find.byType(MiniPlayerBar)).height, 0);

      final container = ProviderScope.containerOf(tester.element(find.byType(MiniPlayerBar)));
      final a = track('a', title: 'Dynamite');
      container
          .read(playerProvider.notifier)
          .setTrack(
            a,
            queue: [
              a,
              track('b', title: 'Butter'),
            ],
          );
      await tester.pump();
      await tester.pump();
      expect(find.text('Dynamite'), findsOneWidget);

      await tester.tap(find.byTooltip('Next track'));
      await tester.pump();
      expect(find.text('Butter'), findsOneWidget);

      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      expect(find.byTooltip('Play'), findsOneWidget);
    });

    screenTest('tapping it opens the full player', (tester) async {
      setUpFakes();
      await pumpScreen(tester, const Scaffold(body: Column(children: [Spacer(), MiniPlayerBar()])));
      final container = ProviderScope.containerOf(tester.element(find.byType(MiniPlayerBar)));
      container.read(playerProvider.notifier).setTrack(track('a', title: 'Dynamite'));
      await tester.pump();
      await tester.pump();

      await tester.tap(find.text('Dynamite'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('player'), findsOneWidget);
    });
  });

  group('room overview', () {
    StudioMember member(String id, String name, StudioRole role) =>
        StudioMember(id: id, name: name, role: role);

    final dynamite = track('1', title: 'Dynamite', artist: 'BTS');
    final butter = track('2', title: 'Butter', artist: 'BTS');

    screenTest('titles the room by name and shows its songs and who is here', (tester) async {
      setUpFakes();
      studios.members_ = [
        member('u2', 'jin', StudioRole.singer),
        member('me', 'mina', StudioRole.producer),
      ];
      await pumpScreen(
        tester,
        RoomOverviewScreen(roomId: 'r1', roomName: 'Night Owls', songs: [dynamite, butter]),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Night Owls'), findsOneWidget);
      expect(find.text("Public · You're hosting"), findsOneWidget);
      expect(find.text('Anyone with the link can join'), findsOneWidget);
      expect(find.text('SONGS · 2'), findsOneWidget);
      expect(find.text('BTS · plays first'), findsOneWidget);
      expect(find.text('BTS · up next'), findsOneWidget);
      expect(find.text('IN THE ROOM · 2'), findsOneWidget);
      // You first, whatever order the server sends.
      expect(find.text('You (host) and jin'), findsOneWidget);
      expect(find.text('Leaving closes the room for everyone'), findsOneWidget);
    });

    screenTest('a private room shows its code on screen, and Copy copies it', (tester) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      setUpFakes();
      studios.members_ = [member('me', 'mina', StudioRole.producer)];
      await pumpScreen(tester, const RoomOverviewScreen(roomId: 'r1', inviteCode: 'XYZ789'));
      await tester.pump();
      await tester.pump();

      expect(find.text("Private · You're hosting"), findsOneWidget);
      expect(find.text('XYZ789'), findsOneWidget);
      expect(find.text("They'll need this code to join"), findsOneWidget);

      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(copied, ['XYZ789']);
      expect(find.text('Copied'), findsOneWidget);

      // And back, after a moment.
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Copy'), findsOneWidget);
    });

    screenTest('Share invite link opens the share sheet with the code', (tester) async {
      setUpFakes();
      studios.members_ = [member('me', 'mina', StudioRole.producer)];
      await pumpScreen(tester, const RoomOverviewScreen(roomId: 'r1', inviteCode: 'XYZ789'));
      await tester.pump();
      await tester.pump();

      await tester.tap(find.text('Share invite link'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Share Room Code'), findsOneWidget);
      expect(find.text('Copy Room Code'), findsOneWidget);
      expect(find.text('Copy Invite Link'), findsOneWidget);
      expect(find.text('Share via Message'), findsOneWidget);
    });

    screenTest('a public room offers the link but no code', (tester) async {
      setUpFakes();
      studios.members_ = [member('me', 'mina', StudioRole.producer)];
      await pumpScreen(tester, const RoomOverviewScreen(roomId: 'r1'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Copy'), findsNothing);

      await tester.tap(find.text('Share invite link'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Share Room Invite'), findsOneWidget);
      expect(find.text('Copy Room Code'), findsNothing);
      expect(find.text('Copy Invite Link'), findsOneWidget);
      expect(find.text('Share via Message'), findsOneWidget);
    });

    screenTest('Share via Message sends the code and link to the share sheet', (tester) async {
      const channel = MethodChannel('dev.fluttercommunity.plus/share');
      final shared = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        shared.add((call.arguments as Map)['text'] as String);
        return 'com.example.messages'; // The app the user picked.
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null),
      );
      setUpFakes();
      studios.members_ = [member('me', 'mina', StudioRole.producer)];
      await pumpScreen(tester, const RoomOverviewScreen(roomId: 'r1', inviteCode: 'XYZ789'));
      await tester.pump();
      await tester.pump();

      await tester.tap(find.text('Share invite link'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.ensureVisible(find.text('Share via Message'));
      await tester.tap(find.text('Share via Message'));
      await tester.pump();

      expect(shared, [
        'Join my Crowd Singing collab on Chumme! 🎤\n'
            'Room code: XYZ789\n'
            'chumme://collaboration/join-private-room?studioId=r1&code=XYZ789',
      ]);
    });

    screenTest('without a room it shows just you, with nothing to share or start', (tester) async {
      setUpFakes();
      await pumpScreen(tester, const RoomOverviewScreen());
      await tester.pump();

      expect(find.text('IN THE ROOM · 1'), findsOneWidget);
      expect(find.text('Share invite link'), findsNothing);
      expect(find.text('Pick a song to start singing'), findsOneWidget);
    });

    screenTest('Edit opens the picker on the songs and takes back the new picks', (tester) async {
      setUpFakes();
      pickerResult = [butter, dynamite];
      studios.members_ = [member('me', 'mina', StudioRole.producer)];
      await pumpScreen(tester, RoomOverviewScreen(roomId: 'r1', songs: [dynamite]));
      await tester.pump();
      expect(find.text('SONGS · 1'), findsOneWidget);

      await tester.tap(find.text('Edit'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('song list 1'), findsOneWidget);

      await tester.tap(find.text('pick'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('SONGS · 2'), findsOneWidget);
      expect(find.text('BTS · plays first'), findsOneWidget);
      expect(find.text('Butter'), findsOneWidget);
    });

    screenTest('with no songs, Pick songs opens the picker', (tester) async {
      setUpFakes();
      pickerResult = [dynamite];
      studios.members_ = [member('me', 'mina', StudioRole.producer)];
      await pumpScreen(tester, const RoomOverviewScreen(roomId: 'r1'));
      await tester.pump();
      expect(find.text('Pick a song to start singing'), findsOneWidget);

      await tester.tap(find.text('Pick songs'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('song list 0'), findsOneWidget);

      await tester.tap(find.text('pick'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Dynamite'), findsOneWidget);
      expect(find.text('Leaving closes the room for everyone'), findsOneWidget);
    });

    screenTest('Start singing tells the room the first song and opens the karaoke screen as host', (
      tester,
    ) async {
      setUpFakes();
      studios.members_ = [member('me', 'mina', StudioRole.producer)];
      await pumpScreen(
        tester,
        RoomOverviewScreen(roomId: 'room-9', inviteCode: 'ABC123', songs: [butter, dynamite]),
      );
      await tester.pump();

      await tester.tap(find.text('Start singing'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(socket.emitted.single.$1, 'select_song');
      expect(socket.emitted.single.$2, {'studioId': 'room-9', 'musicId': '2'});
      // The first song is active; the second is queued behind it.
      expect(find.text('karaoke room-9 2 ABC123 1'), findsOneWidget);
    });

    screenTest('a guest leaving leaves the room and goes to the hub', (tester) async {
      setUpFakes();
      studios.members_ = [
        member('host', 'jin', StudioRole.producer),
        member('me', 'mina', StudioRole.singer),
      ];
      await pumpScreen(tester, const RoomOverviewScreen(roomId: 'r1'));
      await tester.pump();
      await tester.pump();

      await tester.tap(find.bySemanticsLabel('Leave room'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(studios.calls, contains('leave r1'));
      expect(studios.calls, isNot(contains('close r1')));
      expect(socket.emitted.single.$1, 'leave_studio');
      expect(socket.emitted.single.$2, {'studioId': 'r1'});
      expect(find.text('collab hub'), findsOneWidget);
    });

    screenTest('the owner is asked before closing the room for everyone', (tester) async {
      setUpFakes();
      studios.members_ = [
        member('me', 'mina', StudioRole.producer),
        member('u2', 'jin', StudioRole.singer),
      ];
      await pumpScreen(tester, const RoomOverviewScreen(roomId: 'r1'));
      await tester.pump();
      await tester.pump();

      await tester.tap(find.bySemanticsLabel('Leave room'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Close this room?'), findsOneWidget);

      // Staying changes nothing.
      await tester.tap(find.text('Stay'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(studios.calls, isNot(contains('close r1')));
      expect(find.text("Public · You're hosting"), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Leave room'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Close room'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(studios.calls, contains('close r1'));
      expect(socket.emitted.single.$1, 'close_studio');
      expect(socket.emitted.single.$2, {'studioId': 'r1'});
      expect(find.text('collab hub'), findsOneWidget);
    });

    screenTest('the back gesture asks the owner too', (tester) async {
      setUpFakes();
      studios.members_ = [member('me', 'mina', StudioRole.producer)];
      await pumpScreen(tester, const RoomOverviewScreen(roomId: 'r1'));
      await tester.pump();
      await tester.pump();

      unawaited(Navigator.of(tester.element(find.text('IN THE ROOM · 1'))).maybePop());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Close this room?'), findsOneWidget);
      expect(find.text('root'), findsNothing);

      await tester.tap(find.text('Stay'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('IN THE ROOM · 1'), findsOneWidget);
      expect(studios.calls, isNot(contains('close r1')));
    });

    screenTest('Close room in the options menu asks first too', (tester) async {
      setUpFakes();
      studios.members_ = [member('me', 'mina', StudioRole.producer)];
      await pumpScreen(tester, const RoomOverviewScreen(roomId: 'r1', roomName: 'Night Owls'));
      await tester.pump();
      await tester.pump();

      await tester.tap(find.bySemanticsLabel('Room options'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('My recordings'), findsOneWidget);

      await tester.tap(find.text('Close room'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Close this room?'), findsOneWidget);
    });

    screenTest('a failed leave still leaves', (tester) async {
      setUpFakes();
      final failing = _ThrowingStudios()..members_ = [member('me', 'mina', StudioRole.singer)];
      await pumpScreen(tester, const RoomOverviewScreen(roomId: 'r1'), studiosRepo: failing);
      await tester.pump();
      await tester.pump();

      await tester.tap(find.bySemanticsLabel('Leave room'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('collab hub'), findsOneWidget);
    });
  });

  group('lobby', () {
    // The big digit; the member-count badge can also say "1".
    Finder countdown(String digit) => find.byWidgetPredicate(
      (w) => w is Text && w.data == digit && w.style?.fontSize == ChummeType.displayLg,
    );

    Widget lobby(LobbyRole role, {String? roomId}) => LobbyScreen(
      roomId: roomId,
      songTitle: 'Dynamite',
      artist: 'BTS',
      coverArt: '',
      userRole: role,
    );

    screenTest('admin: counts singers ready and counts down from Start Session', (tester) async {
      setUpFakes();
      await pumpScreen(tester, lobby(LobbyRole.admin));
      await tester.pump();

      expect(find.text('Dynamite'), findsOneWidget);
      expect(find.text('BTS'), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);
      expect(find.text('1/1 singers ready'), findsOneWidget);
      expect(find.text('0 listeners watching'), findsOneWidget);

      await tester.tap(find.text('Start Session'));
      await tester.pump();
      expect(countdown('3'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(countdown('2'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(countdown('1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('🎵'), findsOneWidget);

      // With no singing screen to go to, it says so and resets.
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.textContaining('isn’t available'), findsOneWidget);
      expect(find.text('Start Session'), findsOneWidget);
    });

    screenTest('singer: ready toggles, and so does the microphone', (tester) async {
      setUpFakes();
      await pumpScreen(tester, lobby(LobbyRole.singer));
      await tester.pump();

      expect(find.text('Singer'), findsOneWidget);
      expect(find.text('Tap when Ready'), findsOneWidget);
      expect(find.text('Waiting for admin to start...'), findsOneWidget);
      expect(find.text('0/1 singers ready'), findsOneWidget);

      await tester.tap(find.text('Tap when Ready'));
      await tester.pump();
      expect(find.text('Ready to Sing!'), findsOneWidget);
      expect(find.text('1/1 singers ready'), findsOneWidget);

      expect(find.text('Ready to record'), findsOneWidget);
      await tester.tap(find.byTooltip('Mute microphone'));
      await tester.pump();
      expect(find.text('Muted'), findsOneWidget);
      expect(find.byTooltip('Unmute microphone'), findsOneWidget);
    });

    screenTest('listener: watching mode', (tester) async {
      setUpFakes();
      await pumpScreen(tester, lobby(LobbyRole.listener));
      await tester.pump();

      expect(find.text('Listener'), findsOneWidget);
      expect(find.text('Watching mode'), findsOneWidget);
      expect(find.text('Watching Session'), findsOneWidget);
      expect(find.text('Volume'), findsOneWidget);
    });

    screenTest('the members panel lists the real members; an admin can remove one', (tester) async {
      setUpFakes();
      studios.members_ = [
        const StudioMember(id: 'me', name: 'mina', role: StudioRole.producer),
        const StudioMember(id: 'u2', name: 'jin', role: StudioRole.singer),
        const StudioMember(id: 'u3', name: 'rm', role: StudioRole.listener),
      ];
      await pumpScreen(tester, lobby(LobbyRole.admin, roomId: 'r1'));
      await tester.pump();
      await tester.pump();

      expect(find.text('2/2 singers ready'), findsOneWidget);
      expect(find.text('1 listener watching'), findsOneWidget);

      await tester.tap(find.byIcon(PhosphorIconsBold.users));
      // One frame to start the slide, then time for it to run.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Members (3)'), findsOneWidget);
      expect(find.text('SINGERS (2)'), findsOneWidget);
      expect(find.text('LISTENERS (1)'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('jin'), findsOneWidget);

      // Singers come first, so the first remove button is jin's.
      await tester.tap(find.byIcon(PhosphorIconsRegular.userMinus).first);
      await tester.pump();
      expect(find.text('jin'), findsNothing);
      expect(find.text('Members (2)'), findsOneWidget);

      await tester.tap(find.byTooltip('Close members list'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    });

    screenTest('a singer sees members but cannot moderate them', (tester) async {
      setUpFakes();
      studios.members_ = [
        const StudioMember(id: 'host', name: 'jin', role: StudioRole.producer),
        const StudioMember(id: 'me', name: 'mina', role: StudioRole.singer),
      ];
      await pumpScreen(tester, lobby(LobbyRole.singer, roomId: 'r1'));
      await tester.pump();
      await tester.pump();

      await tester.tap(find.byIcon(PhosphorIconsBold.users));
      // One frame to start the slide, then time for it to run.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('jin'), findsOneWidget);
      expect(find.bySemanticsLabel('Remove jin from the room'), findsNothing);
    });
  });

  group('collab hub', () {
    screenTest('shows the hero and your music, and opens the library', (tester) async {
      setUpFakes();
      await pumpScreen(tester, const CollabScreen());

      expect(find.text('Collaboration'), findsOneWidget);
      expect(find.text('Crowdsinging'), findsOneWidget);
      expect(find.text('Find a room'), findsOneWidget);
      expect(find.text('Music Playlist'), findsOneWidget);
      expect(find.text('My Recordings'), findsOneWidget);

      await tester.tap(find.text('Music Playlist'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('library'), findsOneWidget);
    });

    screenTest('My Recordings opens your recordings', (tester) async {
      setUpFakes();
      await pumpScreen(tester, const CollabScreen());

      await tester.tap(find.text('My Recordings'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('my recordings'), findsOneWidget);
    });

    screenTest('Find a room opens the room browser', (tester) async {
      setUpFakes();
      await pumpScreen(tester, const CollabScreen());

      await tester.tap(find.text('Find a room'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('room browser'), findsOneWidget);
    });
  });

  group('room browser', () {
    Studio room(
      String id,
      String name, {
      String ownerId = 'u2',
      String owner = 'jin',
      String? code,
      String? song = 'song1',
      int active = 1,
      int total = 2,
    }) => Studio(
      id: id,
      name: name,
      ownerId: ownerId,
      ownerName: owner,
      keyPassword: code,
      activeSongId: song,
      studioType: 'CROWDSINGING',
      activeMembers: active,
      totalMembers: total,
    );

    /// Opens the browser and lets the list load and the rows settle in.
    Future<void> open(WidgetTester tester) async {
      music.onMusics = () async => [track('song1', title: 'Dynamite', artist: 'BTS')];
      await pumpScreen(tester, const RoomBrowserScreen());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    screenTest('lists rooms by their song, with who is in them', (tester) async {
      setUpFakes();
      studios.rooms = [
        room('a', 'Night Owls', active: 3, total: 5),
        room('b', 'Secret Stage', code: 'ABC123', active: 0, total: 1),
      ];
      await open(tester);

      expect(find.text('Crowdsinging'), findsOneWidget);
      expect(find.text('LIVE NOW · 2'), findsOneWidget);
      expect(find.text('Night Owls'), findsOneWidget);
      expect(find.text('Dynamite · BTS'), findsNWidgets(2));
      expect(find.text('3 singing · by jin'), findsOneWidget);
      // A private room says it needs a code instead of who runs it.
      expect(find.text('Nobody singing yet · code needed'), findsOneWidget);
      // Neither is mine.
      expect(find.text('Your room'), findsNothing);
      expect(find.byTooltip('More options for Night Owls'), findsNothing);
    });

    screenTest('hides rooms with no song, except your own', (tester) async {
      setUpFakes();
      studios.rooms = [
        room('a', 'Ready Room'),
        room('b', 'Still Setting Up', song: null),
        room('c', 'My Fresh Room', song: null, ownerId: 'me', owner: 'mina'),
      ];
      await open(tester);

      expect(find.text('Ready Room'), findsOneWidget);
      expect(find.text('Still Setting Up'), findsNothing);
      expect(find.text('My Fresh Room'), findsOneWidget);
      expect(find.text('No song picked yet'), findsOneWidget);
      expect(find.text('Your room'), findsOneWidget);
      expect(find.text('Resume'), findsOneWidget);
    });

    screenTest('an empty list offers to start a room, straight to that tab', (tester) async {
      setUpFakes();
      await open(tester);

      expect(find.text('No rooms live right now'), findsOneWidget);
      // The tab, and the button.
      expect(find.text('Start a room'), findsNWidgets(2));

      await tester.tap(find.text('Refresh'));
      await settle(tester);
      expect(studios.calls.where((c) => c == 'studios'), hasLength(2));

      await tester.tap(find.text('Start a room').last);
      await settle(tester);
      expect(find.text('Start room'), findsOneWidget);
      expect(find.text('WHO CAN JOIN'), findsOneWidget);
    });

    screenTest('a failed load says so and retries', (tester) async {
      setUpFakes();
      studios.failure = ApiException(message: 'Server is down', kind: ApiErrorKind.server);
      await open(tester);
      expect(find.text('Server is down'), findsOneWidget);

      studios
        ..failure = null
        ..rooms = [room('a', 'Back Online')];
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Back Online'), findsOneWidget);
    });

    screenTest('a room closing anywhere refreshes the list', (tester) async {
      setUpFakes();
      studios.rooms = [room('a', 'Night Owls')];
      await open(tester);
      expect(studios.calls.where((c) => c == 'studios'), hasLength(1));

      studios.rooms = const [];
      socket.fire('studio_closed', {'studioId': 'a'});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(studios.calls.where((c) => c == 'studios'), hasLength(2));
      expect(find.text('Night Owls'), findsNothing);
      expect(find.text('No rooms live right now'), findsOneWidget);

      // And it stops listening when you leave.
      await tester.pumpWidget(const SizedBox());
      expect(socket.listenerCount('studio_closed'), 0);
    });

    screenTest('a public room is joined straight away and opens the karaoke screen', (
      tester,
    ) async {
      setUpFakes();
      studios.rooms = [room('a', 'Night Owls')];
      await open(tester);

      await tester.tap(find.text('Night Owls'));
      await settle(tester);
      // No code for a public room, and no song: the room's is waiting there.
      expect(studios.calls, contains('join a -'));
      expect(find.text('karaoke a - - -'), findsOneWidget);
    });

    screenTest('the "one moment" cover shows while joining', (tester) async {
      setUpFakes();
      studios.rooms = [room('a', 'Night Owls')];
      studios.joinGate = Completer<void>();
      await open(tester);

      await tester.tap(find.text('Night Owls'));
      await tester.pump();
      expect(find.byType(CollabLoadingSplash), findsOneWidget);

      studios.joinGate!.complete();
      await settle(tester);
      expect(find.text('karaoke a - - -'), findsOneWidget);
    });

    screenTest('a failed join says why and stays on the list', (tester) async {
      setUpFakes();
      studios.rooms = [room('a', 'Night Owls')];
      studios.joinFailure = ApiException(message: 'Room is full', kind: ApiErrorKind.server);
      await open(tester);

      await tester.tap(find.text('Night Owls'));
      await settle(tester);
      expect(find.text('Room is full'), findsOneWidget);
      expect(find.byType(CollabLoadingSplash), findsNothing);
      expect(find.textContaining('karaoke'), findsNothing);
    });

    screenTest('a guest needs all six characters of a private room code', (tester) async {
      setUpFakes();
      studios.rooms = [room('a', 'Secret Stage', code: 'ABC123')];
      await open(tester);

      await tester.tap(find.text('Secret Stage'));
      await settle(tester);
      expect(find.text('Enter the room code'), findsOneWidget);

      // Letters and numbers only, shouted.
      await tester.enterText(find.byType(TextField), 'ab-12');
      await tester.pump();
      expect(find.text('AB12'), findsOneWidget);
      await tester.tap(find.text('Join room'));
      await settle(tester);
      expect(find.text('Enter the room code'), findsOneWidget);
      expect(studios.calls.where((c) => c.startsWith('join')), isEmpty);

      await tester.enterText(find.byType(TextField), 'ab12cd9');
      await tester.pump();
      expect(find.text('AB12CD'), findsOneWidget);
      await tester.tap(find.text('Join room'));
      await settle(tester);
      expect(find.text('Enter the room code'), findsNothing);
      // The code the guest typed is the key.
      expect(studios.calls, contains('join a AB12CD'));
      expect(find.text('karaoke a - AB12CD -'), findsOneWidget);
    });

    screenTest('a wrong code keeps the sheet open and says so beside the field', (tester) async {
      setUpFakes();
      studios.rooms = [room('a', 'Secret Stage', code: 'ABC123')];
      studios.joinFailure = ApiException(
        message: 'Invalid key',
        kind: ApiErrorKind.server,
        statusCode: 403,
      );
      await open(tester);

      await tester.tap(find.text('Secret Stage'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'RAP12X');
      await tester.pump();
      await tester.tap(find.text('Join room'));
      await settle(tester);

      expect(find.text('Enter the room code'), findsOneWidget);
      expect(find.text("That code didn't match. Check it with the host."), findsOneWidget);
      // No toast, no cover, and the code is still there to fix.
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(CollabLoadingSplash), findsNothing);
      expect(find.text('RAP12X'), findsOneWidget);

      // Fixing it clears the message, and the right code gets in.
      await tester.enterText(find.byType(TextField), 'ABC12');
      await tester.pump();
      expect(find.textContaining("didn't match"), findsNothing);

      studios.joinFailure = null;
      await tester.enterText(find.byType(TextField), 'ABC123');
      await tester.pump();
      await tester.tap(find.text('Join room'));
      await settle(tester);
      expect(find.text('karaoke a - ABC123 -'), findsOneWidget);
    });

    screenTest('any other join failure is said in the sheet too', (tester) async {
      setUpFakes();
      studios.rooms = [room('a', 'Secret Stage', code: 'ABC123')];
      studios.joinFailure = ApiException(message: 'Room is full', kind: ApiErrorKind.server);
      await open(tester);

      await tester.tap(find.text('Secret Stage'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'ABC123');
      await tester.pump();
      await tester.tap(find.text('Join room'));
      await settle(tester);

      expect(find.text('Enter the room code'), findsOneWidget);
      expect(find.text('Room is full'), findsOneWidget);
    });

    screenTest('Cancel leaves the code sheet without joining', (tester) async {
      setUpFakes();
      studios.rooms = [room('a', 'Secret Stage', code: 'ABC123')];
      await open(tester);

      await tester.tap(find.text('Secret Stage'));
      await settle(tester);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(find.text('Enter the room code'), findsNothing);
      expect(studios.calls.where((c) => c.startsWith('join')), isEmpty);
    });

    screenTest('the host of a private room resumes it without the code', (tester) async {
      setUpFakes();
      studios.rooms = [room('a', 'My Private', code: 'ABC123', ownerId: 'me', owner: 'mina')];
      await open(tester);

      await tester.tap(find.text('Resume'));
      await settle(tester);
      expect(find.text('Enter the room code'), findsNothing);
      // Their own room's code goes in for them.
      expect(studios.calls, contains('join a ABC123'));
      expect(find.text('karaoke a - ABC123 -'), findsOneWidget);
    });

    screenTest('only the host can delete, from the ⋯ menu, after confirming', (tester) async {
      setUpFakes();
      studios.rooms = [room('r9', 'My Room', ownerId: 'me', owner: 'mina')];
      await open(tester);

      Future<void> askToDelete() async {
        await tester.tap(find.byTooltip('More options for My Room'));
        await settle(tester);
        await tester.tap(find.text('Delete room'));
        await settle(tester);
      }

      await askToDelete();
      expect(find.text('Delete this room?'), findsOneWidget);

      // Cancel changes nothing.
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(studios.calls, isNot(contains('close r9')));

      studios.rooms = const [];
      await askToDelete();
      await tester.tap(find.text('Delete'));
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 600));

      expect(studios.calls, contains('close r9'));
      expect(studios.calls.where((c) => c == 'studios'), hasLength(2));
      expect(find.text('My Room'), findsNothing);
    });

    screenTest('a failed delete says so', (tester) async {
      setUpFakes();
      final failing = _ThrowingStudios()..rooms = [room('r9', 'My Room', ownerId: 'me')];
      await pumpScreen(tester, const RoomBrowserScreen(), studiosRepo: failing);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      await tester.tap(find.byTooltip('More options for My Room'));
      await settle(tester);
      await tester.tap(find.text('Delete room'));
      await settle(tester);
      await tester.tap(find.text('Delete'));
      await settle(tester);
      expect(find.text('nope'), findsOneWidget);
      expect(find.text('My Room'), findsOneWidget);
    });

    group('create', () {
      final dynamite = track('1', title: 'Dynamite', artist: 'BTS');
      final butter = track('2', title: 'Butter', artist: 'BTS');

      Future<void> openCreate(WidgetTester tester) async {
        await open(tester);
        // The tab; the empty list's button says the same.
        await tester.tap(find.text('Start a room').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }

      Future<void> pickInForm(WidgetTester tester, List<Track> songs) async {
        pickerResult = songs;
        await tester.tap(find.text('Pick songs'));
        await settle(tester);
        await tester.tap(find.text('pick'));
        await settle(tester);
      }

      screenTest('starts off until there are songs and a name, and says which is missing', (
        tester,
      ) async {
        setUpFakes();
        await openCreate(tester);
        expect(find.text('Pick a song and name your room to start'), findsOneWidget);

        await tester.tap(find.text('Start room'));
        await settle(tester);
        expect(studios.calls.where((c) => c.startsWith('create')), isEmpty);

        await tester.enterText(find.byType(TextField), '  Karaoke Night  ');
        await tester.pump();
        expect(find.text('Pick a song to start'), findsOneWidget);
        await tester.tap(find.text('Start room'));
        await settle(tester);
        expect(studios.calls.where((c) => c.startsWith('create')), isEmpty);

        await tester.enterText(find.byType(TextField), '   ');
        await pickInForm(tester, [dynamite]);
        expect(find.text('Name your room to start'), findsOneWidget);
      });

      screenTest('counts the name up to 30 characters', (tester) async {
        setUpFakes();
        await openCreate(tester);
        expect(find.text('0/30'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'x' * 40);
        await tester.pump();
        expect(find.text('30/30'), findsOneWidget);
      });

      screenTest('the song slot opens the picker and shows the picks', (tester) async {
        setUpFakes();
        await openCreate(tester);

        await pickInForm(tester, [dynamite, butter]);
        expect(find.text('Dynamite'), findsOneWidget);
        expect(find.text('BTS · +1 up next'), findsOneWidget);

        // Change reopens it on the picks so far.
        await tester.tap(find.text('Change'));
        await settle(tester);
        expect(find.text('song list 2'), findsOneWidget);
      });

      screenTest('a public room, the default, opens room-ready with its name and songs', (
        tester,
      ) async {
        setUpFakes();
        await openCreate(tester);

        await pickInForm(tester, [dynamite, butter]);
        await tester.enterText(find.byType(TextField), '  Karaoke Night  ');
        await tester.pump();
        expect(find.text('You can add more songs from inside the room'), findsOneWidget);
        await tester.tap(find.text('Start room'));
        await settle(tester);

        expect(studios.calls, contains('create Karaoke Night -'));
        expect(find.text('overview new1 null Karaoke Night 2'), findsOneWidget);
      });

      screenTest('a private room is made with a six-character code, passed on', (tester) async {
        setUpFakes();
        await openCreate(tester);

        await pickInForm(tester, [dynamite]);
        await tester.enterText(find.byType(TextField), 'Secret Stage');
        await tester.tap(find.text('Private'));
        await tester.pump();
        await tester.tap(find.text('Start room'));
        await settle(tester);

        final create = studios.calls.singleWhere((c) => c.startsWith('create'));
        final code = create.split(' ').last;
        expect(code, matches(RegExp(r'^[A-Z0-9]{6}$')));
        expect(find.text('overview new1 $code Secret Stage 1'), findsOneWidget);
      });

      screenTest('covers the screen while the room is made', (tester) async {
        setUpFakes();
        studios.createGate = Completer<void>();
        await openCreate(tester);
        expect(find.byType(CollabLoadingSplash), findsNothing);

        await pickInForm(tester, [dynamite]);
        await tester.enterText(find.byType(TextField), 'Karaoke Night');
        await tester.pump();
        await tester.tap(find.text('Start room'));
        await tester.pump();
        expect(find.byType(CollabLoadingSplash), findsOneWidget);

        studios.createGate!.complete();
        await settle(tester);
        expect(find.byType(CollabLoadingSplash), findsNothing);
        expect(find.text('overview new1 null Karaoke Night 1'), findsOneWidget);
      });

      screenTest('a failed create stays put and says why', (tester) async {
        setUpFakes();
        studios.failure = ApiException(message: 'Name taken', kind: ApiErrorKind.server);
        await openCreate(tester);

        await pickInForm(tester, [dynamite]);
        await tester.enterText(find.byType(TextField), 'Karaoke Night');
        await tester.pump();
        await tester.tap(find.text('Start room'));
        await settle(tester);

        expect(find.text('Name taken'), findsOneWidget);
        expect(find.byType(CollabLoadingSplash), findsNothing);
        expect(find.text('Start room'), findsOneWidget);
      });
    });
  });

  group('shared links', () {
    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    screenTest('a shared song loads, plays and shows the player', (tester) async {
      setUpFakes();
      music.onTrack = (id) async => track(id, title: 'Dynamite', artist: 'BTS');
      await pumpScreen(tester, const SharedSongScreen(songId: 's1'));
      await settle(tester);

      expect(music.calls, contains('track s1'));
      expect(find.text('Dynamite'), findsOneWidget);
      expect(find.bySemanticsLabel('Pause Dynamite'), findsOneWidget);
    });

    screenTest("a song that's gone says so, and Retry tries again", (tester) async {
      setUpFakes();
      music.onTrack = (_) async =>
          throw ApiException(message: 'Song not found', kind: ApiErrorKind.server);
      await pumpScreen(tester, const SharedSongScreen(songId: 's1'));
      await settle(tester);

      expect(find.text("This song isn't available"), findsOneWidget);
      expect(find.text('Song not found'), findsOneWidget);

      music.onTrack = (id) async => track(id, title: 'Dynamite');
      await tester.tap(find.text('Retry'));
      await settle(tester);
      expect(find.text('Dynamite'), findsOneWidget);
    });

    screenTest('an invite joins the room and opens it in its place', (tester) async {
      setUpFakes();
      final router = await pumpScreen(
        tester,
        const JoinRoomLinkScreen(studioId: 'r1', code: 'ABC123'),
      );
      await settle(tester);

      expect(studios.calls, contains('join r1 ABC123'));
      expect(find.text('karaoke r1 - ABC123 -'), findsOneWidget);

      // Leaving the room skips the invite.
      router.pop();
      await settle(tester);
      expect(find.text('root'), findsOneWidget);
    });

    screenTest('an invite that fails says why, and Retry joins again', (tester) async {
      setUpFakes();
      studios.joinFailure = ApiException(message: 'Wrong code', kind: ApiErrorKind.server);
      await pumpScreen(tester, const JoinRoomLinkScreen(studioId: 'r1', code: 'NOPE00'));
      await settle(tester);

      expect(find.text("Couldn't join the room"), findsOneWidget);
      expect(find.text('Wrong code'), findsOneWidget);
      expect(find.textContaining('karaoke'), findsNothing);

      studios.joinFailure = null;
      await tester.tap(find.text('Retry'));
      await settle(tester);
      expect(find.text('karaoke r1 - NOPE00 -'), findsOneWidget);
    });
  });

  test('Studio reads a room from the list endpoint', () {
    final studio = Studio.fromJson({
      'id': 'a',
      'name': 'Night Owls',
      'ownerId': 'u2',
      'owner': {'id': 'u2', 'name': 'jin'},
      'keyPassword': 'ABC123',
      'activeSongId': 'song1',
      'studioType': 'CROWDSINGING',
      'members': [
        {'isActive': true},
        {'isActive': false},
        {'isActive': true},
      ],
    });
    expect(studio.isPrivate, isTrue);
    expect(studio.hasSong, isTrue);
    expect(studio.ownerName, 'jin');
    expect(studio.activeMembers, 2);
    expect(studio.totalMembers, 3);
    expect(studio.deleted, isFalse);

    final bare = Studio.fromJson({
      'id': 'b',
      'name': 'x',
      'activeSongId': null,
      'deletedAt': 'then',
    });
    expect(bare.isPrivate, isFalse);
    expect(bare.hasSong, isFalse);
    expect(bare.totalMembers, 0);
    expect(bare.deleted, isTrue);
  });

  test('route helpers leave out empty params', () {
    expect(Routes.collabRoomOverviewLocation(), Routes.collabRoomOverview);
    expect(
      Routes.collabRoomOverviewLocation(roomId: 'r', inviteCode: '', roomName: 'Night Owls'),
      '${Routes.collabRoomOverview}?roomId=r&roomName=Night+Owls',
    );
    expect(
      Routes.collabLobbyLocation(songTitle: 'S', artist: 'A', inviteCode: 'C', userRole: 'singer'),
      contains('roomType=private'),
    );
    expect(
      Routes.collabLobbyLocation(songTitle: 'S', artist: 'A'),
      allOf(contains('roomType=public'), contains('userRole=admin'), isNot(contains('roomId'))),
    );
  });

  test('the karaoke route carries the room, the song and the key, and drops what is empty', () {
    expect(
      Routes.lyricsRecordingLocation(
        studioId: 'r1',
        songId: 's1',
        keyPassword: 'ABC123',
        queueSongIds: ['s2', 's3'],
      ),
      '/lyrics-recording?studioId=r1&songId=s1&keyPassword=ABC123&queueSongIds=s2%2Cs3',
    );
    // A joiner has no song.
    expect(
      Routes.lyricsRecordingLocation(studioId: 'r1', keyPassword: ''),
      '/lyrics-recording?studioId=r1',
    );
    expect(Routes.lyricsRecordingLocation(), Routes.lyricsRecording);
  });
}

/// Pushes without awaiting, which a test doesn't need.
void unawaitedPush(GoRouter router, String location) {
  // ignore: discarded_futures
  router.push<void>(location);
}

class _ThrowingStudios extends FakeStudioRepository {
  @override
  Future<void> leave(String studioId) async =>
      throw ApiException(message: 'nope', kind: ApiErrorKind.server);

  @override
  Future<void> close(String studioId) async =>
      throw ApiException(message: 'nope', kind: ApiErrorKind.server);
}
