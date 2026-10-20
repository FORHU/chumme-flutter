import 'dart:async';

import 'package:chumme/app/app.dart';
import 'package:chumme/app/deep_links.dart';
import 'package:chumme/app/router.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/features/collab/widgets/share_invite_sheet.dart';
import 'package:chumme/features/settings/legal/legal_document_screen.dart';
import 'package:chumme/features/shell/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const _mina = AppUser(
  id: 'me',
  email: 'mina@x.y',
  username: 'mina',
  name: 'Mina',
  onboardingCompleted: true,
);

class _FakeAuthSession extends AuthSession {
  _FakeAuthSession(this._initial);

  final AuthState _initial;

  @override
  AuthState build() => _initial;
}

class _IntroDone extends SplashIntroDone {
  @override
  bool build() => true;
}

void main() {
  group('deepLinkLocation', () {
    String? at(String link) => deepLinkLocation(Uri.parse(link));

    test('a shared album opens in the library', () {
      expect(at('chumme://album/a1'), '/collab/playlist/album?albumId=a1');
      // RN can leave the host empty.
      expect(at('chumme:///album/a1'), '/collab/playlist/album?albumId=a1');
    });

    test('a shared song opens the player', () {
      expect(at('chumme://song/s1'), '/collab/playlist/song?songId=s1');
    });

    test('room invites join the room, with its code when it has one', () {
      expect(
        at('chumme://collaboration/join-private-room?studioId=r1&code=ABC123'),
        '/collab/room-browser/join?studioId=r1&code=ABC123',
      );
      expect(
        at('chumme://collaboration/join-private-room?studioId=r1'),
        '/collab/room-browser/join?studioId=r1',
      );
      // RN's invite from inside a room.
      expect(
        at('chumme://lyrics-recording?studioId=r1&keyPassword=ABC123'),
        '/collab/room-browser/join?studioId=r1&code=ABC123',
      );
    });

    test('opens the invite this app shares', () {
      expect(
        deepLinkLocation(Uri.parse(studioInviteUrl('r1', inviteCode: 'ABC123'))),
        '/collab/room-browser/join?studioId=r1&code=ABC123',
      );
    });

    test('has nothing for other links', () {
      for (final link in [
        'https://mychumme.com/album/a1',
        'chumme://album',
        'chumme://album/a1/tracks',
        'chumme://collaboration/join-private-room?code=ABC123',
        'chumme://lyrics-recording',
        'chumme://user/u1',
      ]) {
        expect(at(link), isNull, reason: link);
      }
    });
  });

  group('DeepLinks', () {
    late StreamController<Uri> links;

    setUp(() => links = StreamController<Uri>());
    tearDown(() => links.close());

    /// The app, with stand-ins showing the location a link went to.
    Future<GoRouter> pump(
      WidgetTester tester, {
      AuthState auth = const Authenticated(_mina),
    }) async {
      Widget at(GoRouterState s) => Scaffold(body: Text('${s.uri}'));
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('home')),
          ),
          GoRoute(path: Routes.collabAlbum, builder: (_, s) => at(s)),
          GoRoute(path: Routes.collabSharedSong, builder: (_, s) => at(s)),
          GoRoute(path: Routes.collabJoinRoom, builder: (_, s) => at(s)),
          GoRoute(path: Routes.lyricsRecording, builder: (_, s) => at(s)),
          GoRoute(path: Routes.myRecordings, builder: (_, s) => at(s)),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            routerProvider.overrideWithValue(router),
            appLinksProvider.overrideWithValue(links.stream),
            authSessionProvider.overrideWith(() => _FakeAuthSession(auth)),
            splashIntroDoneProvider.overrideWith(_IntroDone.new),
          ],
          child: const ChummeApp(),
        ),
      );
      return router;
    }

    PendingDeepLink pendingOf(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(ChummeApp)))
            .read(pendingDeepLinkProvider);

    testWidgets('opens a link right away in the app', (tester) async {
      await pump(tester);

      links.add(Uri.parse('chumme://album/a1'));
      await tester.pumpAndSettle();

      expect(find.text('/collab/playlist/album?albumId=a1'), findsOneWidget);
    });

    testWidgets('holds a link for the router while signed out', (tester) async {
      await pump(tester, auth: const Unauthenticated());

      links.add(Uri.parse('chumme://song/s1'));
      await tester.pumpAndSettle();

      expect(find.text('home'), findsOneWidget);
      expect(pendingOf(tester).take(), '/collab/playlist/song?songId=s1');
    });

    testWidgets('waits while the user is in a room, then opens when they leave', (tester) async {
      final router = await pump(tester);
      unawaited(router.push(Routes.lyricsRecordingLocation(studioId: 'r1')));
      await tester.pumpAndSettle();
      unawaited(router.push(Routes.myRecordings));
      await tester.pumpAndSettle();

      links.add(Uri.parse('chumme://song/s1'));
      await tester.pumpAndSettle();
      expect(find.text('That link opens when you leave the room.'), findsOneWidget);
      expect(find.text(Routes.myRecordings), findsOneWidget);

      // Still in the room, under My Recordings.
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('/lyrics-recording?studioId=r1'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('/collab/playlist/song?songId=s1'), findsOneWidget);
      expect(pendingOf(tester).isHeld, isFalse);
    });

    testWidgets('lets links it has nothing for go', (tester) async {
      await pump(tester);

      links.add(Uri.parse('chumme://user/u1'));
      await tester.pumpAndSettle();

      expect(find.text('home'), findsOneWidget);
      expect(pendingOf(tester).isHeld, isFalse);
    });
  });

  testWidgets('the router opens a held link in place of the home tab', (tester) async {
    final container = ProviderContainer(
      overrides: [
        appLinksProvider.overrideWithValue(const Stream.empty()),
        authSessionProvider.overrideWith(() => _FakeAuthSession(const Authenticated(_mina))),
        splashIntroDoneProvider.overrideWith(_IntroDone.new),
      ],
    );
    addTearDown(container.dispose);
    // Any held location; the Terms are the lightest screen to build.
    container.read(pendingDeepLinkProvider).hold('${Routes.terms}?readOnly=1');

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const ChummeApp()),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LegalDocumentScreen), findsOneWidget);
    expect(container.read(pendingDeepLinkProvider).isHeld, isFalse);
  });
}
