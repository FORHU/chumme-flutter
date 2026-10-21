import 'package:chumme/app/router.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/widgets/widgets.dart';
import 'package:chumme/features/collab/data/music_models.dart';
import 'package:chumme/features/collab/data/music_repository.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
import 'package:chumme/features/collab/widgets/library_widgets.dart';
import 'package:chumme/features/moderation/data/moderation_repository.dart';
import 'package:chumme/features/profile/screens/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../collab/fakes.dart';
import '../moderation/fakes.dart';

const _me = AppUser(id: 'me', email: 'mina@x.y', username: 'mina', name: 'Mina Park');

class _FakeAuthSession extends AuthSession {
  @override
  AuthState build() => const Authenticated(_me);

  @override
  Future<void> refreshUser() async {}
}

void main() {
  late FakeMusicRepository music;

  setUp(() => music = FakeMusicRepository());

  /// The Profile tab with each destination stubbed by its path.
  Future<GoRouter> pump(WidgetTester tester) async {
    GoRoute stub(String path) => GoRoute(path: path, builder: (_, s) => Text('at ${s.uri}'));
    final router = GoRouter(
      initialLocation: Routes.profile,
      routes: [
        GoRoute(path: Routes.profile, builder: (_, _) => const ProfileScreen()),
        stub(Routes.profileLiked),
        stub(Routes.profilePlaylist),
        stub(Routes.myRecordings),
        stub(Routes.collab),
        stub(Routes.community),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_FakeAuthSession.new),
          likedSongsStoreProvider.overrideWithValue(InMemoryLikedSongsStore()),
          moderationRepositoryProvider.overrideWithValue(FakeModerationRepository()),
          musicRepositoryProvider.overrideWithValue(music),
        ],
        child: MaterialApp.router(
          theme: buildChummeTheme(),
          // The ambient background drifts forever otherwise.
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  /// The page's own scroller, not the playlist shelf's.
  final page = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );

  Future<void> tapRow(WidgetTester tester, String title) async {
    // A group builds all its rows at once, so scroll the row itself in.
    await tester.scrollUntilVisible(find.text(title), 200, scrollable: page);
    await tester.ensureVisible(find.text(title));
    await tester.pumpAndSettle();
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  /// The value on the trailing side of a row, if it has one.
  String? countOn(String title) {
    final texts = find
        .descendant(of: find.widgetWithText(ChummeListRow, title), matching: find.byType(Text))
        .evaluate()
        .map((e) => (e.widget as Text).data)
        .where((d) => d != title);
    return texts.firstOrNull;
  }

  /// A playlist card's second line.
  String? subtitleOn(String title) => find
      .descendant(of: find.widgetWithText(ShelfCard, title), matching: find.byType(Text))
      .evaluate()
      .map((e) => (e.widget as Text).data)
      .where((d) => d != title)
      .firstOrNull;

  testWidgets('the shelf leaves 30% of a card showing at the edge', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    music.onPlaylists = () async => [
      for (var i = 0; i < 5; i++) Playlist(id: 'p$i', name: 'List $i'),
    ];
    await pump(tester);
    await tester.scrollUntilVisible(find.text('New playlist'), 200, scrollable: page);

    // Bringing the card into view scrolled the shelf too; put it back.
    tester
        .state<ScrollableState>(
          find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.right),
        )
        .position
        .jumpTo(0);
    await tester.pump();

    final cards = find.byType(ShelfCard);
    final third = tester.getRect(cards.at(2));
    expect(tester.getRect(cards.at(0)).left, 16, reason: 'lines up with the page gutter');
    expect(tester.getRect(cards.at(1)).right, lessThan(390), reason: 'two whole cards');
    expect((390 - third.left) / third.width, closeTo(0.3, 0.01));
  });

  testWidgets('liked count and playlists show; each opens in the Profile tab', (tester) async {
    music.onLiked = () async => [
      const Track(id: '1', title: 'Dynamite'),
      const Track(id: '2', title: 'Butter'),
    ];
    music.onPlaylists = () async => [
      const Playlist(
        id: 'p1',
        name: 'Road trip',
        tracks: [Track(id: '1', title: 'Dynamite')],
      ),
      const Playlist(id: 'p2', name: 'Empty one'),
    ];
    await pump(tester);

    await tester.scrollUntilVisible(find.text('Empty one'), 200, scrollable: page);
    expect(countOn('Liked Songs'), '2');
    expect(subtitleOn('Road trip'), '1 song');
    expect(subtitleOn('Empty one'), '0 songs');

    await tapRow(tester, 'Road trip');
    expect(find.text('at ${Routes.profilePlaylistLocation('p1')}'), findsOneWidget);
  });

  testWidgets('no liked songs shows no count', (tester) async {
    await pump(tester);
    expect(countOn('Liked Songs'), isNull);
  });

  for (final (row, path) in [
    ('Liked Songs', Routes.profileLiked),
    ('My Recordings', Routes.myRecordings),
    ('Collabs', Routes.collab),
  ]) {
    testWidgets('$row opens $path', (tester) async {
      await pump(tester);
      await tapRow(tester, row);
      expect(find.text('at $path'), findsOneWidget);
    });
  }

  testWidgets('a failed playlist load retries on tap', (tester) async {
    music.onPlaylists = () async => throw Exception('offline');
    await pump(tester);

    await tester.scrollUntilVisible(find.text('Couldn’t load'), 200, scrollable: page);
    await tester.ensureVisible(find.text('Couldn’t load'));
    await tester.pumpAndSettle();
    music.onPlaylists = () async => [const Playlist(id: 'p1', name: 'Road trip')];
    await tester.tap(find.text('Couldn’t load'));
    await tester.pumpAndSettle();

    expect(find.text('Couldn’t load'), findsNothing);
    expect(find.text('Road trip'), findsOneWidget);
    expect(find.text('New playlist'), findsOneWidget);
  });
}
