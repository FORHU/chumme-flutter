import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chumme/app/router.dart';
import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/files/device_files.dart';
import 'package:chumme/core/files/file_upload_repository.dart';
import 'package:chumme/core/files/image_cropper.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/widgets/widgets.dart';
import 'package:chumme/features/collab/data/music_models.dart';
import 'package:chumme/features/collab/data/music_repository.dart';
import 'package:chumme/features/collab/providers/library_providers.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
import 'package:chumme/features/collab/providers/player_controller.dart';
import 'package:chumme/features/collab/screens/collection_screens.dart';
import 'package:chumme/features/collab/screens/edit_lyrics_screen.dart';
import 'package:chumme/features/collab/screens/playlist_screen.dart';
import 'package:chumme/features/collab/screens/upload_song_screen.dart';
import 'package:chumme/features/collab/widgets/mini_player_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../community/fake_voice_recorder.dart';
import 'fakes.dart';

/// [testWidgets] on a screen wide enough for the library's tab pills. The test
/// font (Ahem) is far wider than Poppins, and a ListView only builds the pills
/// that are in view.
void screenTest(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    tester.view
      ..physicalSize = const Size(700, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await body(tester);
  });
}

void main() {
  const me = AppUser(id: 'me', email: 'me@x.y', username: 'mina', name: 'Mina');

  final dynamite = Track(
    id: '1',
    title: 'Dynamite',
    artistId: 'a1',
    artistName: 'BTS',
    albumId: 'al1',
    albumName: 'BE',
    durationSeconds: 199,
    createdAt: DateTime(2024, 1, 1),
    fileUrl: 'https://cdn.test/1.mp3',
  );
  final butter = Track(
    id: '2',
    title: 'Butter',
    artistId: 'a1',
    artistName: 'BTS',
    albumId: 'al1',
    albumName: 'BE',
    durationSeconds: 164,
    createdAt: DateTime(2024, 3, 1),
    fileUrl: 'https://cdn.test/2.mp3',
  );
  final hype = Track(
    id: '3',
    title: 'Hype Boy',
    artistId: 'a2',
    artistName: 'NewJeans',
    durationSeconds: 179,
    createdAt: DateTime(2024, 2, 1),
    fileUrl: 'https://cdn.test/3.mp3',
  );

  late FakeAudioEngine engine;
  late FakeMusicRepository music;

  void setUpFakes() {
    engine = FakeAudioEngine();
    music = FakeMusicRepository()
      ..onMusics = (() async => [dynamite, butter, hype])
      ..onTrending = (() async => [hype, dynamite])
      ..onArtists = (() async => const [
        ArtistGroup(id: 'a1', name: 'BTS', songCount: 2),
        ArtistGroup(id: 'a2', name: 'NewJeans', songCount: 1),
      ])
      ..onPlaylists = (() async => [
        Playlist(id: 'p1', name: 'Faves', tracks: [dynamite, butter]),
        const Playlist(id: 'p2', name: 'Empty'),
      ])
      ..onPlaylist = ((id) async => id == 'p1'
          ? Playlist(
              id: 'p1',
              name: 'Faves',
              description: 'My favourites',
              tracks: [dynamite, butter],
            )
          : Playlist(id: id, name: 'Empty'));
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
  }

  /// `/start` → [home], on top of `/`, with the real detail screens behind it.
  Future<GoRouter> pump(
    WidgetTester tester,
    Widget home, {
    List<Override> overrides = const [],
    ImageCropper cropper = const _FakeImageCropper(_asFramed),
  }) async {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('root')),
        ),
        GoRoute(path: '/start', builder: (_, _) => home),
        GoRoute(
          path: Routes.collabPlaylistDetail,
          builder: (_, s) =>
              PlaylistDetailScreen(playlistId: s.uri.queryParameters['playlistId'] ?? ''),
        ),
        GoRoute(path: Routes.collabLiked, builder: (_, _) => const LikedSongsScreen()),
        GoRoute(path: Routes.collabUploadSong, builder: (_, _) => const UploadSongScreen()),
        GoRoute(
          path: Routes.collabEditLyrics,
          builder: (_, s) => EditLyricsScreen(
            musicId: s.uri.queryParameters['musicId'] ?? '',
            title: s.uri.queryParameters['title'],
          ),
        ),
        GoRoute(
          path: Routes.collabArtist,
          builder: (_, s) => ArtistDetailScreen(
            artistId: s.uri.queryParameters['artistId'] ?? '',
            artistName: s.uri.queryParameters['name'],
          ),
        ),
        GoRoute(
          path: Routes.collabAlbum,
          builder: (_, s) => AlbumDetailScreen(albumId: s.uri.queryParameters['albumId'] ?? ''),
        ),
        GoRoute(
          path: Routes.collabSongDetails,
          builder: (_, _) => const Scaffold(body: Text('player')),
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
          musicRepositoryProvider.overrideWithValue(music),
          currentUserProvider.overrideWithValue(me),
          imageCropperProvider.overrideWithValue(cropper),
          ...overrides,
        ],
        child: MaterialApp.router(theme: buildChummeTheme(), routerConfig: router),
      ),
    );
    unawaited(router.push<void>('/start'));
    await settle(tester);
    return router;
  }

  /// A sheet or dialog opens in a frame, then slides in.
  Future<void> openSheet(WidgetTester tester) => settle(tester);

  group('library', () {
    screenTest('All shows recently played, songs, artists, albums and playlists', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());

      expect(find.text('Your Library'), findsOneWidget);
      expect(find.text('Recently Played'), findsOneWidget);
      expect(find.text('Liked Songs'), findsWidgets);
      // The trending shelf, in the order the server sent it.
      expect(find.text('Hype Boy'), findsOneWidget);
      expect(find.text('Dynamite'), findsOneWidget);
      expect(find.text('3:19'), findsOneWidget);
      expect(find.text('Artists'), findsWidgets);
      expect(find.text('BTS'), findsWidgets);
      expect(find.text('BE'), findsOneWidget);
      // The playlists are the last shelf, below the fold.
      await tester.scrollUntilVisible(
        find.text('Faves'),
        200,
        scrollable: find
            .descendant(of: find.byType(RefreshIndicator), matching: find.byType(Scrollable))
            .first,
      );
      expect(find.text('2 songs'), findsOneWidget);
      expect(find.text('Faves'), findsOneWidget);
    });

    screenTest('tapping a song plays it with the rest as the queue, and the mini player appears', (
      tester,
    ) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());

      await tester.tap(find.text('Hype Boy'));
      await tester.pump();
      await tester.pump();

      final state = containerOf(tester).read(playerProvider);
      expect(state.currentTrack, hype);
      expect([for (final t in state.queue) t.id], ['1']);
      expect(find.byType(MiniPlayerBar), findsOneWidget);
      expect(find.byTooltip('Pause'), findsOneWidget);
    });

    screenTest('back stops playback and leaves', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      containerOf(tester).read(playerProvider.notifier).setTrack(hype);
      await tester.pump();
      await tester.pump();

      await tester.tap(find.byIcon(PhosphorIconsBold.caretLeft));
      await settle(tester);

      expect(containerOf(tester).read(playerProvider).isPlaying, isFalse);
      expect(find.text('root'), findsOneWidget);
    });

    screenTest('Songs sorts by the order you pick', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());

      await tester.tap(find.text('Songs').first);
      await settle(tester);
      // Newest first by default: Butter (Mar), Hype Boy (Feb), Dynamite (Jan).
      expect(find.text('Recently Added'), findsOneWidget);
      final byDate = tester.getTopLeft(find.text('Butter')).dy;
      expect(byDate, lessThan(tester.getTopLeft(find.text('Hype Boy')).dy));
      expect(
        tester.getTopLeft(find.text('Hype Boy')).dy,
        lessThan(tester.getTopLeft(find.text('Dynamite')).dy),
      );

      await tester.tap(find.text('Recently Added'));
      await openSheet(tester);
      await tester.tap(find.text('Title A-Z'));
      await settle(tester);

      expect(find.text('Title A-Z'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Butter')).dy,
        lessThan(tester.getTopLeft(find.text('Dynamite')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Dynamite')).dy,
        lessThan(tester.getTopLeft(find.text('Hype Boy')).dy),
      );
    });

    screenTest('Artists and Albums open their songs', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());

      await tester.tap(find.text('Artists').first);
      await settle(tester);
      await tester.tap(find.text('BTS'));
      await settle(tester);
      expect(find.text('2 songs • 6:03'), findsOneWidget);
      expect(find.text('Dynamite'), findsOneWidget);
      expect(find.text('Butter'), findsOneWidget);
      expect(find.text('Hype Boy'), findsNothing);

      await tester.tap(find.byIcon(PhosphorIconsBold.caretLeft));
      await settle(tester);
      await tester.tap(find.text('Albums').first);
      await settle(tester);
      await tester.tap(find.text('BE'));
      await settle(tester);
      expect(find.text('Dynamite'), findsOneWidget);
      expect(find.text('Butter'), findsOneWidget);
    });

    screenTest('a failed load shows the reason above the library, and Retry reloads', (
      tester,
    ) async {
      setUpFakes();
      var failing = true;
      music.onPlaylists = () async {
        if (failing) throw ApiException(message: 'Server is down', kind: ApiErrorKind.server);
        return [const Playlist(id: 'p9', name: 'Back again')];
      };
      await pump(tester, const PlaylistScreen());

      expect(find.text('Server is down'), findsOneWidget);

      failing = false;
      await tester.tap(find.text('Retry'));
      await settle(tester);
      expect(find.text('Server is down'), findsNothing);
      await tester.tap(find.text('Playlists').first);
      await settle(tester);
      expect(find.text('Back again'), findsOneWidget);
    });

    screenTest('recently played is what the player has already played', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      final player = containerOf(tester).read(playerProvider.notifier);

      player.setTrack(butter, queue: [butter, hype]);
      await tester.pump();
      player.playNext();
      await tester.pump();
      await tester.pump();

      // Butter is in history now; it leads the Recently Played shelf.
      expect(find.text('Butter'), findsWidgets);
    });
  });

  group('create playlist', () {
    Future<void> openCreate(WidgetTester tester) async {
      await tester.tap(find.byIcon(PhosphorIconsBold.plus));
      await openSheet(tester);
      await tester.tap(find.text('Create Playlist'));
      await openSheet(tester);
    }

    // The library behind has a New playlist card too.
    final sheetTitle = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text('New playlist'),
    );

    screenTest('asks for a name on submit only; the description is optional', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      await openCreate(tester);

      expect(sheetTitle, findsOneWidget);
      expect(find.text('Please enter a playlist name.'), findsNothing);

      await tester.tap(find.text('Create playlist'));
      await tester.pump();
      expect(find.text('Please enter a playlist name.'), findsOneWidget);
      expect(music.calls.where((c) => c.startsWith('create')), isEmpty);

      // The message clears as soon as the field is valid.
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Road trip');
      await tester.pump();
      expect(find.text('Please enter a playlist name.'), findsNothing);

      await tester.tap(find.text('Create playlist'));
      await settle(tester);
      expect(music.calls.where((c) => c.startsWith('create')), hasLength(1));
    });

    screenTest('creates the playlist, adds the ticked songs in order, and shows it', (
      tester,
    ) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      await openCreate(tester);

      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Road trip');
      await tester.enterText(
        find.widgetWithText(TextField, 'Description (optional)'),
        'For the car',
      );
      await tester.pump();
      // The library behind the sheet has these titles too.
      Finder inPicker(String title) =>
          find.descendant(of: find.byType(CheckboxListTile), matching: find.text(title));
      await tester.tap(inPicker('Hype Boy'));
      await tester.tap(inPicker('Dynamite'));
      await tester.pump();
      expect(find.text('Add songs (2 selected)'), findsOneWidget);

      // The Playlists tab will list it once the list is refetched.
      music.onPlaylists = () async => [
        Playlist(id: 'new1', name: 'Road trip', tracks: [hype, dynamite]),
      ];
      await tester.tap(find.text('Create playlist'));
      await settle(tester);

      expect(
        music.calls,
        containsAllInOrder([
          'create Road trip | For the car | public=true',
          'add new1 3',
          'add new1 1',
        ]),
      );
      expect(sheetTitle, findsNothing);
      expect(find.text('Road trip'), findsOneWidget);
      expect(find.text('2 songs'), findsOneWidget);
    });

    screenTest('a server error stays on the sheet and says why', (tester) async {
      setUpFakes();
      music.onMutation = (call) async {
        if (call == 'create') {
          throw ApiException(message: 'Name already taken', kind: ApiErrorKind.server);
        }
      };
      await pump(tester, const PlaylistScreen());
      await openCreate(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Dup');
      await tester.enterText(find.widgetWithText(TextField, 'Description (optional)'), 'x');
      await tester.tap(find.text('Create playlist'));
      await settle(tester);

      expect(find.text('Name already taken'), findsOneWidget);
      expect(sheetTitle, findsOneWidget);
    });

    screenTest('a picked cover is framed, and the framed square goes up', (tester) async {
      setUpFakes();
      final uploads = FakeFileUploadRepository()
        ..answer = () async =>
            const UploadedFile(id: 'img-1', fileUrl: 'https://cdn.test/images/road.png');
      final picker = _FakeImagePicker(
        () async => PickedImage(file: File('road.jpg'), contentType: 'image/jpeg'),
      );
      final framed = <String>[];
      final cropper = _FakeImageCropper((image) async {
        framed.add(image.file.path);
        return PickedImage(file: File('road_square.png'), contentType: 'image/png');
      });
      await pump(
        tester,
        const PlaylistScreen(),
        overrides: [
          fileUploadRepositoryProvider.overrideWithValue(uploads),
          imagePickerDeviceProvider.overrideWithValue(picker),
        ],
        cropper: cropper,
      );
      await openCreate(tester);
      expect(find.text("Optional. Without one, the first song's cover shows."), findsOneWidget);

      await tester.tap(find.text('Choose image'));
      await settle(tester);
      expect(framed, ['road.jpg']);
      expect(find.text('Change cover'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Road trip');
      await tester.enterText(
        find.widgetWithText(TextField, 'Description (optional)'),
        'For the car',
      );
      await tester.tap(find.text('Create playlist'));
      await settle(tester);

      expect(uploads.uploads.single.category, 'images');
      expect(uploads.uploads.single.contentType, 'image/png');
      expect(uploads.uploads.single.filename, 'playlist_cover.png');
      expect(
        music.calls,
        contains(
          'create Road trip | For the car | public=true | image=https://cdn.test/images/road.png',
        ),
      );
    });

    screenTest('backing out of framing leaves the cover as it was', (tester) async {
      setUpFakes();
      final picker = _FakeImagePicker(
        () async => PickedImage(file: File('road.jpg'), contentType: 'image/jpeg'),
      );
      await pump(
        tester,
        const PlaylistScreen(),
        overrides: [imagePickerDeviceProvider.overrideWithValue(picker)],
        cropper: _FakeImageCropper((_) async => null),
      );
      await openCreate(tester);

      await tester.tap(find.text('Choose image'));
      await settle(tester);
      expect(find.text('Choose image'), findsOneWidget);
      expect(find.text('Remove'), findsNothing);
    });

    screenTest("an image the upload won't take says so, and nothing goes up", (tester) async {
      setUpFakes();
      final uploads = FakeFileUploadRepository();
      final picker = _FakeImagePicker(
        () async => throw const FormatException('Choose a JPEG, PNG or WebP image.'),
      );
      await pump(
        tester,
        const PlaylistScreen(),
        overrides: [
          fileUploadRepositoryProvider.overrideWithValue(uploads),
          imagePickerDeviceProvider.overrideWithValue(picker),
        ],
      );
      await openCreate(tester);

      await tester.tap(find.text('Choose image'));
      await settle(tester);
      expect(find.text('Choose a JPEG, PNG or WebP image.'), findsOneWidget);
      expect(find.text('Change cover'), findsNothing);

      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Road trip');
      await tester.enterText(
        find.widgetWithText(TextField, 'Description (optional)'),
        'For the car',
      );
      await tester.ensureVisible(find.text('Create playlist'));
      await tester.tap(find.text('Create playlist'));
      await settle(tester);
      expect(uploads.uploads, isEmpty);
      expect(music.calls, contains('create Road trip | For the car | public=true'));
    });
  });

  group('playlist detail', () {
    Future<void> openFaves(WidgetTester tester) async {
      await tester.tap(find.text('Playlists').first);
      await settle(tester);
      await tester.tap(find.text('Faves'));
      await settle(tester);
    }

    screenTest('shows the cover details and the songs in order', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);

      expect(find.text('Faves'), findsOneWidget);
      expect(find.text('My favourites'), findsOneWidget);
      expect(find.text('2 songs • 6:03'), findsOneWidget);
      expect(find.text('Dynamite'), findsOneWidget);
      expect(find.text('Butter'), findsOneWidget);
      expect(find.text('Add songs'), findsOneWidget);
    });

    screenTest('Play starts it from the top, naming the playlist', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);

      await tester.tap(find.text('Play'));
      await tester.pump();
      await tester.pump();

      final state = containerOf(tester).read(playerProvider);
      expect(state.currentTrack, dynamite);
      expect(state.activePlaylistName, 'Faves');
      expect(state.activePlaylistId, 'p1');
      expect([for (final t in state.queue) t.id], ['2']);
    });

    screenTest('Shuffle plays everything with shuffle on', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);

      await tester.tap(find.byIcon(PhosphorIconsBold.shuffle));
      await tester.pump();
      await tester.pump();

      final state = containerOf(tester).read(playerProvider);
      expect(state.isShuffled, isTrue);
      expect(state.currentTrack, isNotNull);
      expect(state.queue, hasLength(1));
    });

    screenTest('Remove from Playlist drops the row, then tells the server', (tester) async {
      setUpFakes();
      // The server forgets the song once it's been asked to.
      var removed = false;
      music
        ..onMutation = ((call) async => call == 'remove' ? removed = true : null)
        ..onPlaylist = ((id) async => Playlist(
          id: id,
          name: 'Faves',
          description: 'My favourites',
          tracks: removed ? [dynamite] : [dynamite, butter],
        ));
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);

      await tester.tap(find.byTooltip('More options for Butter'));
      await openSheet(tester);
      await tester.tap(find.text('Remove from Playlist'));
      await settle(tester);

      expect(music.calls, contains('remove p1 2'));
      expect(find.text('Butter'), findsNothing);
    });

    screenTest('a failed remove puts the song back and says why', (tester) async {
      setUpFakes();
      music.onMutation = (call) async {
        if (call == 'remove') {
          throw ApiException(message: 'Could not remove', kind: ApiErrorKind.server);
        }
      };
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);

      await tester.tap(find.byTooltip('More options for Butter'));
      await openSheet(tester);
      await tester.tap(find.text('Remove from Playlist'));
      await settle(tester);

      expect(find.text('Butter'), findsOneWidget);
      expect(find.text('Could not remove'), findsOneWidget);
    });

    screenTest('Undo after a remove puts the song back where it was', (tester) async {
      setUpFakes();
      // A server that really forgets the song, and takes it back.
      var server = [dynamite, butter];
      music
        ..onMutation = ((call) async {
          if (call == 'remove') server = [butter];
          if (call == 'add') server = [...server, dynamite];
          if (call == 'reorder') server = [dynamite, butter];
        })
        ..onPlaylist = ((id) async =>
            Playlist(id: id, name: 'Faves', description: 'My favourites', tracks: server));
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);

      await tester.tap(find.byTooltip('More options for Dynamite'));
      await openSheet(tester);
      await tester.tap(find.text('Remove from Playlist'));
      await settle(tester); // the row plays out
      await settle(tester); // then goes, and the toast comes up
      expect(find.text('Dynamite'), findsNothing);
      expect(find.text('Removed "Dynamite"'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(music.calls, containsAllInOrder(['remove p1 1', 'add p1 1', 'reorder p1 1,2']));
      expect(
        tester.getTopLeft(find.text('Dynamite')).dy,
        lessThan(tester.getTopLeft(find.text('Butter')).dy),
        reason: 'first again, not appended',
      );
    });

    Future<void> dragFirstRowDown(WidgetTester tester) async {
      final gesture = await tester.startGesture(
        tester.getCenter(find.byIcon(PhosphorIconsBold.dotsSixVertical).first),
      );
      await tester.pump();
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(0, 25));
        await tester.pump();
      }
      await gesture.up();
      await tester.pump();
    }

    double rowY(WidgetTester tester, String title) => tester.getTopLeft(find.text(title)).dy;

    screenTest('a new order shows at once, before the server has it', (tester) async {
      setUpFakes();
      final saved = Completer<void>();
      music.onMutation = (call) async {
        if (call == 'reorder') await saved.future;
      };
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);
      expect(rowY(tester, 'Dynamite'), lessThan(rowY(tester, 'Butter')));

      await dragFirstRowDown(tester);
      await settle(tester);

      expect(music.calls, contains('reorder p1 2,1'));
      expect(rowY(tester, 'Butter'), lessThan(rowY(tester, 'Dynamite')));
      saved.complete();
      await settle(tester);
    });

    screenTest('a new order the server refuses goes back, with a toast', (tester) async {
      setUpFakes();
      final answer = Completer<void>();
      music.onMutation = (call) async {
        if (call == 'reorder') {
          await answer.future;
          throw ApiException(message: 'Server is down', kind: ApiErrorKind.server);
        }
      };
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);

      await dragFirstRowDown(tester);
      await settle(tester);
      expect(rowY(tester, 'Butter'), lessThan(rowY(tester, 'Dynamite')));

      answer.complete();
      await settle(tester);
      expect(rowY(tester, 'Dynamite'), lessThan(rowY(tester, 'Butter')));
      expect(find.text('Could not save the new order. Server is down'), findsOneWidget);
    });

    screenTest('added songs show at once, and come off with a toast if refused', (tester) async {
      setUpFakes();
      final answer = Completer<void>();
      music.onMutation = (call) async {
        if (call == 'add') {
          await answer.future;
          throw ApiException(message: 'Playlist is full', kind: ApiErrorKind.server);
        }
      };
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);

      await tester.tap(find.text('Add songs'));
      await openSheet(tester);
      await tester.tap(find.text('Hype Boy'));
      await tester.pump();
      await tester.tap(find.text('Add 1'));
      await settle(tester);

      // The sheet has closed and the song is on the playlist already.
      expect(find.text('Add 1'), findsNothing);
      expect(find.text('Hype Boy'), findsOneWidget);
      expect(find.text('3 songs • 9:02'), findsOneWidget);

      answer.complete();
      await settle(tester);
      expect(find.text('Hype Boy'), findsNothing);
      expect(find.text('2 songs • 6:03'), findsOneWidget);
      expect(find.text('Could not add "Hype Boy". Playlist is full'), findsOneWidget);
    });

    screenTest('Delete asks first, then deletes and goes back', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);

      await tester.tap(find.byTooltip('Playlist options').first);
      await openSheet(tester);
      await tester.tap(find.text('Delete Playlist'));
      await openSheet(tester);
      expect(find.textContaining('Are you sure you want to delete "Faves"'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(music.calls.where((c) => c.startsWith('delete')), isEmpty);

      await tester.tap(find.byTooltip('Playlist options').first);
      await openSheet(tester);
      await tester.tap(find.text('Delete Playlist'));
      await openSheet(tester);
      music.onPlaylists = () async => const [];
      await tester.tap(find.text('Delete'));
      await settle(tester);

      expect(music.calls, contains('delete p1'));
      expect(find.text('Your Library'), findsOneWidget);
      expect(find.text('Faves'), findsNothing);
    });

    screenTest('deleting the playlist that is playing stops it', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);
      await tester.tap(find.text('Play'));
      await tester.pump();
      await tester.pump();
      expect(containerOf(tester).read(playerProvider).activePlaylistId, 'p1');

      await tester.tap(find.byTooltip('Playlist options').first);
      await openSheet(tester);
      await tester.tap(find.text('Delete Playlist'));
      await openSheet(tester);
      await tester.tap(find.text('Delete'));
      await settle(tester);

      final state = containerOf(tester).read(playerProvider);
      expect(state.currentTrack, isNull);
      expect(state.queue, isEmpty);
    });

    screenTest('Add songs lists the library, marks what is already in, and adds the rest', (
      tester,
    ) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);

      await tester.tap(find.text('Add songs'));
      await openSheet(tester);
      expect(find.text('Already in playlist'), findsNWidgets(2));
      expect(find.text('Add'), findsOneWidget);

      await tester.tap(find.text('Hype Boy'));
      await tester.pump();
      await tester.tap(find.text('Add 1'));
      await settle(tester);

      expect(music.calls, contains('add p1 3'));
      expect(music.calls.where((c) => c.startsWith('add p1 1')), isEmpty);
    });

    screenTest('Edit changes the name and description', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);

      await tester.tap(find.byTooltip('Playlist options').first);
      await openSheet(tester);
      await tester.tap(find.text('Edit Playlist'));
      await openSheet(tester);
      expect(find.text('Edit playlist'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Best of');
      await tester.tap(find.text('Save'));
      await settle(tester);

      expect(music.calls, contains('update p1 Best of | My favourites'));
      expect(find.text('Edit playlist'), findsNothing);
    });

    screenTest('Edit changes the cover, or takes it off', (tester) async {
      setUpFakes();
      music.onPlaylist = (id) async => Playlist(
        id: 'p1',
        name: 'Faves',
        description: 'My favourites',
        coverUrl: 'https://cdn.test/images/old.jpg',
        tracks: [dynamite, butter],
      );
      final uploads = FakeFileUploadRepository()
        ..answer = () async =>
            const UploadedFile(id: 'img-1', fileUrl: 'https://cdn.test/images/new.png');
      final picker = _FakeImagePicker(
        () async => PickedImage(file: File('new.png'), contentType: 'image/png'),
      );
      await pump(
        tester,
        const PlaylistScreen(),
        overrides: [
          fileUploadRepositoryProvider.overrideWithValue(uploads),
          imagePickerDeviceProvider.overrideWithValue(picker),
        ],
      );
      await openFaves(tester);

      Future<void> openEdit() async {
        await tester.tap(find.byTooltip('Playlist options').first);
        await openSheet(tester);
        await tester.tap(find.text('Edit Playlist'));
        await openSheet(tester);
      }

      await openEdit();
      expect(find.text('Shown on the playlist and in your library.'), findsOneWidget);
      await tester.tap(find.text('Change cover'));
      await settle(tester);
      await tester.tap(find.text('Save'));
      await settle(tester);

      expect(uploads.uploads.single.filename, 'playlist_cover.png');
      expect(
        music.calls,
        contains('update p1 Faves | My favourites | image=https://cdn.test/images/new.png'),
      );

      await openEdit();
      await tester.tap(find.text('Remove'));
      await tester.pump();
      expect(find.text('Choose image'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await settle(tester);

      expect(music.calls, contains('update p1 Faves | My favourites | image='));
      expect(uploads.uploads, hasLength(1));
    });

    screenTest('an empty playlist says so, and Play does nothing', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      await tester.tap(find.text('Playlists').first);
      await settle(tester);
      await tester.tap(find.text('Empty'));
      await settle(tester);

      expect(find.text('This playlist is empty'), findsOneWidget);
      await tester.tap(find.text('Play'));
      await tester.pump();
      expect(containerOf(tester).read(playerProvider).currentTrack, isNull);
    });

    screenTest('a playlist that will not load can be retried', (tester) async {
      setUpFakes();
      var failing = true;
      music.onPlaylist = (id) async {
        if (failing) throw ApiException(message: 'Server is down', kind: ApiErrorKind.server);
        return Playlist(id: id, name: 'Faves', tracks: [dynamite]);
      };
      await pump(tester, const PlaylistScreen());
      await openFaves(tester);
      expect(find.text('Server is down'), findsOneWidget);

      failing = false;
      await tester.tap(find.text('Retry'));
      await settle(tester);
      expect(find.text('Dynamite'), findsOneWidget);
    });
  });

  group('liked songs', () {
    screenTest('lists what you liked, newest first, and refreshes on open', (tester) async {
      setUpFakes();
      music.onLiked = () async => [butter, dynamite];
      await pump(tester, const PlaylistScreen());

      await tester.tap(find.text('Liked Songs').first);
      await settle(tester);

      expect(music.calls.where((c) => c == 'liked'), isNotEmpty);
      expect(find.text('2 songs • 6:03'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Butter')).dy,
        lessThan(tester.getTopLeft(find.text('Dynamite')).dy),
      );
    });

    screenTest('Unlike all asks, then empties the list', (tester) async {
      setUpFakes();
      music.onLiked = () async => [butter, dynamite];
      await pump(tester, const PlaylistScreen());
      await tester.tap(find.text('Liked Songs').first);
      await settle(tester);

      await tester.tap(find.byTooltip('Liked Songs options').first);
      await openSheet(tester);
      await tester.tap(find.text('Unlike all songs'));
      await openSheet(tester);
      await tester.tap(find.text('Unlike all'));
      await settle(tester);

      expect(containerOf(tester).read(likedSongsProvider), isEmpty);
      expect(music.calls, containsAll(['toggleLike 1', 'toggleLike 2']));
      expect(find.text('Songs you like will show up here'), findsOneWidget);
    });

    screenTest('a like that the server refuses is put back', (tester) async {
      setUpFakes();
      music.onLiked = () async => [dynamite];
      await pump(tester, const PlaylistScreen());
      await tester.pump();
      final container = containerOf(tester);
      await container.read(likedSongsProvider.notifier).refresh();
      expect(container.read(likedIdsProvider), {'1'});

      music.onToggleLike = (_, _) async =>
          throw ApiException(message: 'no', kind: ApiErrorKind.server);
      await expectLater(
        container.read(likedSongsProvider.notifier).toggle(dynamite),
        throwsA(isA<ApiException>()),
      );

      expect(container.read(likedIdsProvider), {'1'});
    });

    screenTest('the server has the last word on whether a song is liked', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      final container = containerOf(tester);
      await container.read(likedSongsProvider.notifier).refresh();

      // We tap like; the server says it was already liked, so it toggles to unliked.
      music.onToggleLike = (_, _) async => false;
      final liked = await container.read(likedSongsProvider.notifier).toggle(butter);

      expect(liked, isFalse);
      expect(container.read(likedIdsProvider), isEmpty);
    });
  });

  group('track options', () {
    screenTest('every song can have its lyrics edited, or be deleted', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());

      for (final title in ['Dynamite', 'Hype Boy']) {
        await tester.tap(find.byTooltip('More options for $title').first);
        await openSheet(tester);
        expect(find.text('Edit Lyrics'), findsOneWidget);
        expect(find.text('Delete Song'), findsOneWidget);
        Navigator.of(tester.element(find.text('Play Next'))).pop();
        await settle(tester);
      }
    });

    screenTest('a delete the server refuses says why and keeps the song', (tester) async {
      setUpFakes();
      music.onMutation = (call) async {
        if (call == 'deleteMusic') {
          throw ApiException(message: 'Not your song', kind: ApiErrorKind.server);
        }
      };
      await pump(tester, const PlaylistScreen());

      await tester.tap(find.byTooltip('More options for Dynamite').first);
      await openSheet(tester);
      await tester.tap(find.text('Delete Song'));
      await settle(tester);
      await tester.tap(find.text('Delete'));
      await settle(tester);

      expect(find.text('Not your song'), findsOneWidget);
      expect(music.deleted, isEmpty);
      expect(find.byTooltip('More options for Dynamite'), findsWidgets);
    });

    screenTest('Delete Song asks, then drops it from the server, the player and the lists', (
      tester,
    ) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      final container = containerOf(tester);
      container.read(playerProvider.notifier).setTrack(hype, queue: [hype, dynamite]);
      await tester.pump();
      final loads = music.calls.where((c) => c == 'allMusics').length;

      await tester.tap(find.byTooltip('More options for Hype Boy').first);
      await openSheet(tester);
      await tester.tap(find.text('Delete Song'));
      await settle(tester);
      expect(find.textContaining('It will be removed for everyone'), findsOneWidget);

      // Cancel leaves it alone.
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(music.deleted, isEmpty);

      await tester.tap(find.byTooltip('More options for Hype Boy').first);
      await openSheet(tester);
      await tester.tap(find.text('Delete Song'));
      await settle(tester);
      await tester.tap(find.text('Delete'));
      await settle(tester);

      expect(music.deleted, ['3']);
      expect(container.read(playerProvider).currentTrack, isNull);
      expect(container.read(playerProvider).queue.map((t) => t.id), isNot(contains('3')));
      expect(music.calls.where((c) => c == 'allMusics').length, greaterThan(loads));
      expect(find.text('"Hype Boy" deleted'), findsOneWidget);
    });

    screenTest('Edit Lyrics loads them, checks them as you type, and saves', (tester) async {
      setUpFakes();
      music.onLyricsForEditing = (id) async => (lyrics: '(0:05) Hey', durationSeconds: 179.0);
      await pump(tester, const PlaylistScreen());

      await tester.tap(find.byTooltip('More options for Hype Boy').first);
      await openSheet(tester);
      await tester.tap(find.text('Edit Lyrics'));
      await settle(tester);

      expect(find.byType(EditLyricsScreen), findsOneWidget);
      expect(find.widgetWithText(TextField, '(0:05) Hey'), findsOneWidget);
      expect(find.text('Synced: 1 line, 0:05 to 0:05'), findsOneWidget);
      Finder save() => find.widgetWithText(ChummeButton, 'Save Lyrics');
      // Nothing changed yet.
      expect(tester.widget<ChummeButton>(save()).onPressed, isNull);

      // Past the song's 2:59: not saved.
      await tester.enterText(find.byType(TextField), '(0:05) Hey (3:30) Bye');
      await tester.pump();
      expect(find.text('3:30 is after the song ends (2:59).'), findsOneWidget);
      expect(tester.widget<ChummeButton>(save()).onPressed, isNull);

      await tester.enterText(find.byType(TextField), '(0:05) Hey (0:09) Boy (0:12)');
      await tester.pump();
      expect(find.text('Synced: 2 lines, 0:05 to 0:12'), findsOneWidget);
      await tester.tap(save());
      await settle(tester);

      expect(music.savedLyrics.single, (id: '3', lyrics: '(0:05) Hey (0:09) Boy (0:12)'));
      expect(find.byType(EditLyricsScreen), findsNothing);
      expect(find.text('Lyrics saved'), findsOneWidget);
    });

    screenTest('Edit Lyrics asks before throwing away unsaved changes', (tester) async {
      setUpFakes();
      music.onLyricsForEditing = (id) async => (lyrics: 'Old words', durationSeconds: null);
      await pump(tester, const PlaylistScreen());
      await tester.tap(find.byTooltip('More options for Hype Boy').first);
      await openSheet(tester);
      await tester.tap(find.text('Edit Lyrics'));
      await settle(tester);

      await tester.enterText(find.byType(TextField), 'New words');
      await tester.pump();
      await tester.tap(find.byIcon(PhosphorIconsBold.x));
      await settle(tester);
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(find.text('Keep editing'));
      await settle(tester);
      expect(find.byType(EditLyricsScreen), findsOneWidget);

      await tester.tap(find.byIcon(PhosphorIconsBold.x));
      await settle(tester);
      await tester.tap(find.text('Discard'));
      await settle(tester);
      expect(find.byType(EditLyricsScreen), findsNothing);
      expect(music.savedLyrics, isEmpty);
    });

    screenTest('a save the server refuses says why and stays', (tester) async {
      setUpFakes();
      music
        ..onLyricsForEditing = ((id) async => (lyrics: 'Old', durationSeconds: null))
        ..onMutation = ((call) async {
          if (call == 'updateLyrics') {
            throw ApiException(message: 'Not your song', kind: ApiErrorKind.server);
          }
        });
      await pump(tester, const PlaylistScreen());
      await tester.tap(find.byTooltip('More options for Hype Boy').first);
      await openSheet(tester);
      await tester.tap(find.text('Edit Lyrics'));
      await settle(tester);

      await tester.enterText(find.byType(TextField), 'New');
      await tester.pump();
      await tester.tap(find.widgetWithText(ChummeButton, 'Save Lyrics'));
      await settle(tester);

      expect(find.text('Not your song'), findsOneWidget);
      expect(find.byType(EditLyricsScreen), findsOneWidget);
    });

    screenTest('Play Next and Add to Queue change the queue', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());
      final container = containerOf(tester);
      container.read(playerProvider.notifier).setTrack(hype);
      await tester.pump();
      await tester.pump();

      await tester.tap(find.byTooltip('More options for Dynamite').first);
      await openSheet(tester);
      await tester.tap(find.text('Play Next'));
      await settle(tester);
      expect([for (final t in container.read(playerProvider).queue) t.id], ['1']);

      await tester.tap(find.byTooltip('More options for Dynamite').first);
      await openSheet(tester);
      await tester.tap(find.text('Add to Queue'));
      await settle(tester);
      expect([for (final t in container.read(playerProvider).queue) t.id], ['1', '1']);
    });

    screenTest('Add to Playlist picks one of yours', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());

      await tester.tap(find.byTooltip('More options for Dynamite').first);
      await openSheet(tester);
      await tester.tap(find.text('Add to Playlist'));
      await openSheet(tester);
      expect(find.text('Add "Dynamite" to'), findsOneWidget);

      await tester.tap(find.text('Empty').last);
      await settle(tester);
      expect(music.calls, contains('add p2 1'));
      expect(find.text('Added to Empty'), findsOneWidget);
    });

    screenTest('Add to Playlist counts the song at once, and takes it back if refused', (
      tester,
    ) async {
      setUpFakes();
      final answer = Completer<void>();
      music.onMutation = (call) async {
        if (call == 'add') {
          await answer.future;
          throw ApiException(message: 'Playlist is full', kind: ApiErrorKind.server);
        }
      };
      await pump(tester, const PlaylistScreen());
      final container = containerOf(tester);
      // The library's list stays loaded, as the Playlists tab keeps it.
      final sub = container.listen(playlistsProvider, (_, _) {});
      addTearDown(sub.close);
      await settle(tester);
      int countOf(String id) =>
          container.read(playlistsProvider).value!.firstWhere((p) => p.id == id).trackCount;

      await tester.tap(find.byTooltip('More options for Dynamite').first);
      await openSheet(tester);
      await tester.tap(find.text('Add to Playlist'));
      await openSheet(tester);
      await tester.tap(find.text('Empty').last);
      await tester.pump();

      expect(find.text('Added to Empty'), findsOneWidget);
      expect(countOf('p2'), 1);

      answer.complete();
      await settle(tester);
      expect(countOf('p2'), 0);
      expect(find.text('Could not add "Dynamite" to Empty. Playlist is full'), findsOneWidget);
    });

    screenTest('a like the server refuses goes back, with a toast', (tester) async {
      setUpFakes();
      final answer = Completer<bool>();
      music.onToggleLike = (_, _) => answer.future;
      await pump(tester, const PlaylistScreen());
      final container = containerOf(tester);

      await tester.tap(find.byTooltip('More options for Dynamite').first);
      await openSheet(tester);
      await tester.tap(find.text('Add to Liked Songs'));
      await tester.pump();
      expect(container.read(likedIdsProvider), contains('1'));

      answer.completeError(ApiException(message: 'Server is down', kind: ApiErrorKind.server));
      await settle(tester);
      expect(container.read(likedIdsProvider), isNot(contains('1')));
      expect(find.text('Could not add "Dynamite" to Liked Songs. Server is down'), findsOneWidget);
    });

    screenTest('a second like tap while the first is on its way is ignored', (tester) async {
      setUpFakes();
      final answer = Completer<bool>();
      music.onToggleLike = (_, _) => answer.future;
      await pump(tester, const PlaylistScreen());
      final likes = containerOf(tester).read(likedSongsProvider.notifier);

      final first = likes.toggle(dynamite);
      final second = await likes.toggle(dynamite);
      expect(second, isTrue, reason: 'still liked: the second tap did nothing');
      answer.complete(true);
      await first;

      expect(music.calls.where((c) => c == 'toggleLike 1'), hasLength(1));
      expect(containerOf(tester).read(likedIdsProvider), contains('1'));
    });

    screenTest('an unlike offers Undo, which likes it again', (tester) async {
      setUpFakes();
      music
        ..onLiked = (() async => [dynamite])
        ..likedIds.add('1');
      await pump(tester, const PlaylistScreen());
      final container = containerOf(tester);
      await container.read(likedSongsProvider.notifier).refresh();
      await tester.pump();

      await tester.tap(find.byTooltip('More options for Dynamite').first);
      await openSheet(tester);
      await tester.tap(find.text('Remove from Liked Songs'));
      await settle(tester);
      expect(container.read(likedIdsProvider), isNot(contains('1')));
      expect(find.text('Removed "Dynamite" from Liked Songs'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(container.read(likedIdsProvider), contains('1'));
      expect(music.calls.where((c) => c == 'toggleLike 1'), hasLength(2));
    });

    screenTest('Add to Liked Songs likes it', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen());

      await tester.tap(find.byTooltip('More options for Dynamite').first);
      await openSheet(tester);
      await tester.tap(find.text('Add to Liked Songs'));
      await settle(tester);

      expect(music.calls, contains('toggleLike 1'));
      expect(containerOf(tester).read(likedIdsProvider), contains('1'));
    });
  });

  group('upload song', () {
    late FakeFileUploadRepository uploads;
    late _FakeUploadDevice device;

    List<Override> uploadOverrides() {
      uploads = FakeFileUploadRepository();
      device = _FakeUploadDevice();
      return [
        fileUploadRepositoryProvider.overrideWithValue(uploads),
        songUploadDeviceProvider.overrideWithValue(device),
      ];
    }

    Future<void> openUpload(WidgetTester tester) async {
      await tester.tap(find.byIcon(PhosphorIconsBold.plus));
      await openSheet(tester);
      await tester.tap(find.text('Upload Song'));
      await settle(tester);
    }

    Finder uploadButton() => find.widgetWithText(ChummeButton, 'Upload Song');

    screenTest('the + menu opens it; Upload waits for a file and a title', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen(), overrides: uploadOverrides());
      await openUpload(tester);

      expect(find.text('Tap to select audio file'), findsOneWidget);
      expect(tester.widget<ChummeButton>(uploadButton()).onPressed, isNull);
    });

    screenTest('fills title and artist from the file name, uploads, and lands on Songs', (
      tester,
    ) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen(), overrides: uploadOverrides());
      await openUpload(tester);

      await tester.tap(find.text('Tap to select audio file'));
      await settle(tester);
      expect(find.text('Sisqo - Incomplete (SPOTISAVER)_065420.mp3'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Incomplete'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Sisqo'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, 'Line one\nLine two');
      await tester.tap(uploadButton());
      await settle(tester);

      expect(uploads.uploads.single.contentType, 'audio/mpeg');
      expect(uploads.uploads.single.category, 'music');
      final sent = music.created.single;
      expect(sent.musicFileId, 'file-1');
      expect(sent.title, 'Sisqo - Incomplete');
      expect(sent.lyrics, 'Line one\nLine two');
      expect(sent.duration, 274);
      expect(sent.coverUrl, isNull);

      // Back on the library, Songs tab, reloaded.
      expect(find.byType(UploadSongScreen), findsNothing);
      expect(find.text('Recently Added'), findsOneWidget);
      expect(find.text('"Incomplete" uploaded'), findsOneWidget);
    });

    screenTest('the picture in the file shows, and goes up as the cover', (tester) async {
      setUpFakes();
      final overrides = uploadOverrides();
      device.coverArt = SongCover(
        file: File('cover.png'),
        bytes: _onePixelPng,
        contentType: 'image/png',
      );
      uploads.answer = () async => uploads.uploads.last.category == 'images'
          ? const UploadedFile(id: 'img-1', fileUrl: 'https://cdn.test/images/cover.png')
          : const UploadedFile(id: 'file-1', fileUrl: 'https://cdn.test/music/song.mp3');
      await pump(tester, const PlaylistScreen(), overrides: overrides);
      await openUpload(tester);
      await tester.tap(find.text('Tap to select audio file'));
      await settle(tester);

      expect(find.byType(Image), findsOneWidget);
      expect(find.byIcon(PhosphorIconsFill.fileAudio), findsNothing);

      await tester.tap(uploadButton());
      await settle(tester);

      final cover = uploads.uploads.last;
      expect(cover.category, 'images');
      expect(cover.contentType, 'image/png');
      expect(cover.filename, 'Sisqo___Incomplete_cover.png');
      expect(music.created.single.musicFileId, 'file-1');
      expect(music.created.single.coverUrl, 'https://cdn.test/images/cover.png');
    });

    screenTest('a cover that fails to go up leaves the song without one', (tester) async {
      setUpFakes();
      final overrides = uploadOverrides();
      device.coverArt = SongCover(
        file: File('cover.png'),
        bytes: _onePixelPng,
        contentType: 'image/png',
      );
      uploads.answer = () async => uploads.uploads.last.category == 'images'
          ? throw ApiException(message: 'Too big', kind: ApiErrorKind.server)
          : const UploadedFile(id: 'file-1', fileUrl: 'https://cdn.test/music/song.mp3');
      await pump(tester, const PlaylistScreen(), overrides: overrides);
      await openUpload(tester);
      await tester.tap(find.text('Tap to select audio file'));
      await settle(tester);

      await tester.tap(uploadButton());
      await settle(tester);

      expect(music.created.single.coverUrl, isNull);
      expect(find.byType(UploadSongScreen), findsNothing);
    });

    screenTest('timed lyrics show what was understood and go up as typed', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen(), overrides: uploadOverrides());
      await openUpload(tester);
      await tester.tap(find.text('Tap to select audio file'));
      await settle(tester);

      const typed =
          '(0:09) Going back to the corner (0:14) Gonna camp (0:19) Got some words (0:33)';
      await tester.enterText(find.byType(TextField).last, typed);
      await tester.pump();

      expect(find.text('Synced: 3 lines, 0:09 to 0:33'), findsOneWidget);
      expect(find.text('Going back to the corner'), findsOneWidget);
      expect(find.text('+ 1 more'), findsOneWidget);

      await tester.tap(uploadButton());
      await settle(tester);
      expect(music.created.single.lyrics, typed);
    });

    screenTest('times that go backwards, or past the song, block the upload', (tester) async {
      setUpFakes();
      await pump(tester, const PlaylistScreen(), overrides: uploadOverrides());
      await openUpload(tester);
      await tester.tap(find.text('Tap to select audio file'));
      await settle(tester);

      await tester.enterText(find.byType(TextField).last, '(0:14) A (0:09) B');
      await tester.pump();
      expect(find.text('(0:09) comes after (0:14). Times have to go forward.'), findsOneWidget);
      expect(tester.widget<ChummeButton>(uploadButton()).onPressed, isNull);

      // The fake song is 4:34 long.
      await tester.enterText(find.byType(TextField).last, '(0:14) A (5:00) B');
      await tester.pump();
      expect(find.text('5:00 is after the song ends (4:34).'), findsOneWidget);
      expect(tester.widget<ChummeButton>(uploadButton()).onPressed, isNull);

      await tester.enterText(find.byType(TextField).last, 'Just words');
      await tester.pump();
      expect(
        find.text('No times found, so the lines will be spread evenly across the song.'),
        findsOneWidget,
      );
      expect(tester.widget<ChummeButton>(uploadButton()).onPressed, isNotNull);
    });

    screenTest('a refused upload says why and stays, ready to retry', (tester) async {
      setUpFakes();
      final overrides = uploadOverrides();
      uploads.answer = () async =>
          throw ApiException(message: 'File too large', kind: ApiErrorKind.server);
      await pump(tester, const PlaylistScreen(), overrides: overrides);
      await openUpload(tester);
      await tester.tap(find.text('Tap to select audio file'));
      await settle(tester);

      await tester.tap(uploadButton());
      await settle(tester);

      expect(find.text('File too large'), findsOneWidget);
      expect(music.created, isEmpty);
      expect(find.byType(UploadSongScreen), findsOneWidget);
      expect(tester.widget<ChummeButton>(uploadButton()).onPressed, isNotNull);
    });
  });
}

/// A 1×1 PNG, for a cover that decodes.
final _onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class _FakeImagePicker extends ImagePickerDevice {
  _FakeImagePicker(this.onPick);

  final Future<PickedImage?> Function() onPick;

  @override
  Future<PickedImage?> pick() => onPick();
}

/// Images don't decode in widget tests, so the framing screen is skipped.
class _FakeImageCropper extends ImageCropper {
  const _FakeImageCropper(this.onSquare);

  final Future<PickedImage?> Function(PickedImage image) onSquare;

  @override
  Future<PickedImage?> crop(
    BuildContext context,
    PickedImage image, {
    double aspectRatio = 1,
    bool round = false,
  }) => onSquare(image);
}

/// Framing that keeps the whole picked image.
Future<PickedImage?> _asFramed(PickedImage image) async => image;

class _FakeUploadDevice extends SongUploadDevice {
  SongCover? coverArt;

  @override
  Future<SongCover?> cover(File file) async => coverArt;

  @override
  Future<PickedAudio?> pick() async => PickedAudio(
    file: File('song.mp3'),
    name: 'Sisqo - Incomplete (SPOTISAVER)_065420.mp3',
    size: 3 * 1024 * 1024,
  );

  @override
  Future<double?> duration(File file) async => 274;
}
