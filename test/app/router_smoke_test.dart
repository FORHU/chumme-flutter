import 'package:chumme/app/router.dart';
import 'package:chumme/core/api/api_client.dart';
import 'package:chumme/core/api/external_http.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/permissions/notification_permission.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/auth/screens/forgot_password_screen.dart';
import 'package:chumme/features/auth/screens/login_screen.dart';
import 'package:chumme/features/auth/screens/onboarding_intro_screen.dart';
import 'package:chumme/features/auth/screens/permissions_screen.dart';
import 'package:chumme/features/auth/screens/reset_password_screen.dart';
import 'package:chumme/features/auth/screens/signup_screen.dart';
import 'package:chumme/features/auth/screens/verify_email_screen.dart';
import 'package:chumme/features/auth/screens/verify_otp_screen.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
import 'package:chumme/features/collab/providers/player_controller.dart';
import 'package:chumme/features/collab/screens/collab_screen.dart';
import 'package:chumme/features/collab/screens/collection_screens.dart';
import 'package:chumme/features/collab/screens/edit_lyrics_screen.dart';
import 'package:chumme/features/collab/screens/join_room_link_screen.dart';
import 'package:chumme/features/collab/screens/lobby_screen.dart';
import 'package:chumme/features/collab/screens/lyrics_recording_screen.dart';
import 'package:chumme/features/collab/screens/my_recordings_screen.dart';
import 'package:chumme/features/collab/screens/playlist_screen.dart';
import 'package:chumme/features/collab/screens/room_browser_screen.dart';
import 'package:chumme/features/collab/screens/room_overview_screen.dart';
import 'package:chumme/features/collab/screens/shared_song_screen.dart';
import 'package:chumme/features/collab/screens/song_details_screen.dart';
import 'package:chumme/features/collab/screens/song_list_screen.dart';
import 'package:chumme/features/collab/screens/upload_song_screen.dart';
import 'package:chumme/features/community/providers/chat_language_provider.dart';
import 'package:chumme/features/community/screens/chat_room_screen.dart';
import 'package:chumme/features/community/screens/circles_screen.dart';
import 'package:chumme/features/community/screens/subcategory_screen.dart';
import 'package:chumme/features/dev/api_check_screen.dart';
import 'package:chumme/features/dev/design_system_screen.dart';
import 'package:chumme/features/dev/large_text_screen.dart';
import 'package:chumme/features/moderation/data/moderation_models.dart';
import 'package:chumme/features/moderation/screens/blocked_accounts_screen.dart';
import 'package:chumme/features/moderation/screens/report_screen.dart';
import 'package:chumme/features/profile/screens/profile_screen.dart';
import 'package:chumme/features/profile/screens/user_profile_screen.dart';
import 'package:chumme/features/settings/legal/legal_document_screen.dart';
import 'package:chumme/features/settings/screens/notifications_screen.dart';
import 'package:chumme/features/settings/screens/privacy_screen.dart';
import 'package:chumme/features/settings/screens/security_login_screen.dart';
import 'package:chumme/features/settings/screens/settings_screen.dart';
import 'package:chumme/features/shell/splash_screen.dart';
import 'package:chumme/features/sports/screens/match_room_screen.dart';
import 'package:chumme/features/sports/screens/sports_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/collab/fakes.dart';
import '../features/community/fake_voice_player.dart';
import '../support/fake_http.dart';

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

class _NoPrompt implements NotificationPermission {
  @override
  Future<bool> isGranted() async => true;

  @override
  Future<void> requestOnce() async {}

  @override
  Future<void> markRequested() async {}

  @override
  Future<bool> allow() async => true;
}

/// Every route a signed-in user can open, with the screen it should build.
/// Query values are made up: the API is offline here, so each screen shows
/// its error or empty state, which is enough to prove it builds.
final _signedIn = <String, Type>{
  Routes.community: CirclesScreen,
  Routes.subcategoryLocation(categoryId: 'c1', categoryName: 'Music'): SubcategoryScreen,
  Routes.chatRoomLocation(roomId: 'r1', roomName: 'Lobby'): ChatRoomScreen,
  Routes.sports: SportsScreen,
  Routes.matchRoomLocation('e1'): MatchRoomScreen,
  Routes.collab: CollabScreen,
  Routes.collabPlaylist: PlaylistScreen,
  Routes.collabPlaylistLocation('p1'): PlaylistDetailScreen,
  Routes.collabLiked: LikedSongsScreen,
  Routes.collabArtistLocation('a1', 'Artist'): ArtistDetailScreen,
  Routes.collabAlbumLocation('al1'): AlbumDetailScreen,
  Routes.collabSharedSongLocation('s1'): SharedSongScreen,
  Routes.collabUploadSong: UploadSongScreen,
  Routes.collabEditLyricsLocation('s1', 'Song'): EditLyricsScreen,
  Routes.collabRoomBrowser: RoomBrowserScreen,
  Routes.collabJoinRoomLocation('r1', code: 'ABC123'): JoinRoomLinkScreen,
  Routes.collabSongList: SongListScreen,
  Routes.collabSongDetails: SongDetailsScreen,
  Routes.collabRoomOverviewLocation(roomId: 'r1', roomName: 'Room'): RoomOverviewScreen,
  Routes.collabLobbyLocation(roomId: 'r1', songTitle: 'Song', artist: 'Artist'): LobbyScreen,
  Routes.lyricsRecordingLocation(studioId: 'r1'): LyricsRecordingScreen,
  Routes.myRecordings: MyRecordingsScreen,
  Routes.userLocation('u1', username: 'jo'): UserProfileScreen,
  Routes.reportLocation(targetType: ReportTargetType.user, targetId: 'u1'): ReportScreen,
  Routes.profile: ProfileScreen,
  Routes.blockedAccounts: BlockedAccountsScreen,
  Routes.profileLiked: LikedSongsScreen,
  Routes.profilePlaylistLocation('p1'): PlaylistDetailScreen,
  Routes.settings: SettingsScreen,
  Routes.securityLogin: SecurityLoginScreen,
  Routes.notificationSettings: NotificationsScreen,
  Routes.privacySettings: PrivacyScreen,
  Routes.terms: LegalDocumentScreen,
  Routes.privacyPolicy: LegalDocumentScreen,
  Routes.apiCheck: ApiCheckScreen,
  Routes.designSystem: DesignSystemScreen,
  Routes.largeText: LargeTextScreen,
};

/// Every route open without a session.
final _signedOut = <String, Type>{
  Routes.onboarding: OnboardingIntroScreen,
  Routes.login: LoginScreen,
  Routes.signup: SignupScreen,
  Routes.withQuery(Routes.verifyEmail, {'email': 'mina@x.y'}): VerifyEmailScreen,
  Routes.withQuery(Routes.verifyOtp, {'email': 'mina@x.y', 'type': OtpFlow.forgotPassword}):
      VerifyOtpScreen,
  Routes.forgotPassword: ForgotPasswordScreen,
  Routes.withQuery(Routes.resetPassword, {'email': 'mina@x.y', 'otpCode': '123456'}):
      ResetPasswordScreen,
  Routes.terms: LegalDocumentScreen,
  Routes.privacyPolicy: LegalDocumentScreen,
  Routes.designSystem: DesignSystemScreen,
};

void main() {
  /// Spinners and skeletons never settle, so pump a fixed while instead.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<GoRouter> pump(WidgetTester tester, AuthState auth, {bool introDone = true}) async {
    // No route answers, so every request fails as if offline.
    final offline = FakeHttp({}).dio();
    final container = ProviderContainer(
      overrides: [
        authSessionProvider.overrideWith(() => _FakeAuthSession(auth)),
        if (introDone) splashIntroDoneProvider.overrideWith(_IntroDone.new),
        dioProvider.overrideWithValue(offline),
        externalDioProvider.overrideWithValue(offline),
        notificationPermissionProvider.overrideWithValue(_NoPrompt()),
        chatLanguageStorageProvider.overrideWithValue(InMemoryChatLanguageStorage()),
        likedSongsStoreProvider.overrideWithValue(InMemoryLikedSongsStore()),
        playerSessionStoreProvider.overrideWithValue(InMemoryPlayerSessionStore()),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(routerProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(theme: buildChummeTheme(), routerConfig: router),
      ),
    );
    await settle(tester);
    return router;
  }

  /// Opens [location] and checks it built [screen] and threw nothing.
  Future<void> open(WidgetTester tester, GoRouter router, String location, Type screen) async {
    router.go(location);
    await settle(tester);
    expect(tester.takeException(), isNull, reason: location);
    expect(find.byType(screen), findsOneWidget, reason: location);
  }

  /// Unmounts the app and lets its timers run out, so none outlive the test.
  Future<void> teardown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('waits on the splash until the session is read', (tester) async {
    await pump(tester, const AuthUnknown());

    expect(find.byType(SplashScreen), findsOneWidget);
    await teardown(tester);
  });

  testWidgets('signed out: every public route builds', (tester) async {
    final router = await pump(tester, const Unauthenticated());
    expect(find.byType(OnboardingIntroScreen), findsOneWidget);

    for (final MapEntry(key: location, value: screen) in _signedOut.entries) {
      await open(tester, router, location, screen);
    }
    await teardown(tester);
  });

  testWidgets('signed out: the app routes go to the intro', (tester) async {
    final router = await pump(tester, const Unauthenticated());

    for (final location in [
      Routes.community,
      Routes.collab,
      Routes.settings,
      Routes.myRecordings,
    ]) {
      await open(tester, router, location, OnboardingIntroScreen);
    }
    await teardown(tester);
  });

  testWidgets('signed in before onboarding: held on the permissions step', (tester) async {
    final router = await pump(
      tester,
      const Authenticated(AppUser(id: 'me', email: 'mina@x.y', username: 'mina', name: 'Mina')),
    );
    expect(find.byType(PermissionsScreen), findsOneWidget);

    await open(tester, router, Routes.collab, PermissionsScreen);
    await teardown(tester);
  });

  // The test surface's default 800×600 stands in for a phone turned sideways.
  for (final (name, size) in [('portrait', const Size(390, 844)), ('landscape', null)]) {
    testWidgets('signed in: every route builds ($name)', (tester) async {
      if (size != null) {
        tester.view
          ..physicalSize = size * 3
          ..devicePixelRatio = 3;
        addTearDown(tester.view.reset);
      }
      final router = await pump(tester, const Authenticated(_mina));
      expect(find.byType(CirclesScreen), findsOneWidget);

      for (final MapEntry(key: location, value: screen) in _signedIn.entries) {
        await open(tester, router, location, screen);
      }
      await teardown(tester);
    });
  }

  // A screen reader reads a button's label and nothing else, so an icon-only
  // button without one is announced as just "button". Offline, each screen
  // shows its error or empty state; the buttons in those are checked too.
  for (final (name, auth, routes) in [
    ('signed out', const Unauthenticated() as AuthState, _signedOut),
    ('signed in', const Authenticated(_mina) as AuthState, _signedIn),
  ]) {
    testWidgets('$name: every button has a label for screen readers', (tester) async {
      final semantics = tester.ensureSemantics();
      tester.view
        ..physicalSize = const Size(390, 844) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final router = await pump(tester, auth);

      final unlabeled = <String>[];
      for (final MapEntry(key: location, value: screen) in routes.entries) {
        await open(tester, router, location, screen);
        final result = await labeledTapTargetGuideline.evaluate(tester);
        if (!result.passed) unlabeled.add('$location\n${result.reason}');
      }
      expect(unlabeled, isEmpty, reason: unlabeled.join('\n\n'));
      await teardown(tester);
      semantics.dispose();
    });
  }

  testWidgets('signed in: the auth screens go home', (tester) async {
    final router = await pump(tester, const Authenticated(_mina));

    for (final location in [Routes.login, Routes.onboarding, Routes.permissions]) {
      await open(tester, router, location, CirclesScreen);
    }
    await teardown(tester);
  });
}
