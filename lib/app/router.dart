import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show ValueKey, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/auth_session.dart';
import '../features/auth/screens/forgot_password_screen.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/onboarding_intro_screen.dart';
import '../features/auth/screens/permissions_screen.dart';
import '../features/auth/screens/reset_password_screen.dart';
import '../features/auth/screens/signup_screen.dart';
import '../features/auth/screens/verify_email_screen.dart';
import '../features/auth/screens/verify_otp_screen.dart';
import '../features/collab/screens/collab_screen.dart';
import '../features/collab/data/music_models.dart';
import '../features/collab/screens/collection_screens.dart';
import '../features/collab/screens/edit_lyrics_screen.dart';
import '../features/collab/providers/karaoke_state.dart';
import '../features/collab/screens/join_room_link_screen.dart';
import '../features/collab/screens/lobby_screen.dart';
import '../features/collab/screens/lyrics_recording_screen.dart';
import '../features/collab/screens/my_recordings_screen.dart';
import '../features/collab/screens/playlist_screen.dart';
import '../features/collab/screens/room_browser_screen.dart';
import '../features/collab/screens/room_overview_screen.dart';
import '../features/collab/screens/shared_song_screen.dart';
import '../features/collab/screens/song_details_screen.dart';
import '../features/collab/screens/song_list_screen.dart';
import '../features/collab/screens/upload_song_screen.dart';
import '../features/community/screens/chat_room_screen.dart';
import '../features/community/screens/circles_screen.dart';
import '../features/community/screens/community_hub_screen.dart';
import '../features/community/screens/community_discussion_screen.dart';
import '../features/dev/api_check_screen.dart';
import '../features/dev/design_system_screen.dart';
import '../features/dev/large_text_screen.dart';
import '../features/moderation/data/moderation_models.dart';
import '../features/moderation/screens/blocked_accounts_screen.dart';
import '../features/moderation/screens/report_screen.dart';
import '../features/profile/screens/profile_screen.dart';
import '../features/profile/screens/user_profile_screen.dart';
import '../features/settings/legal/legal_acceptance.dart';
import '../features/settings/legal/legal_document_screen.dart';
import '../features/settings/screens/notifications_screen.dart';
import '../features/settings/screens/privacy_screen.dart';
import '../features/settings/screens/security_login_screen.dart';
import '../features/settings/screens/settings_screen.dart';
import '../features/shell/home_shell.dart';
import '../features/shell/tab_reselect.dart';
import '../features/shell/splash_screen.dart';
import '../features/sports/data/sport_models.dart';
import '../features/sports/screens/match_room_screen.dart';
import '../features/sports/screens/sports_screen.dart';
import 'deep_links.dart';

/// Route paths. Add new ones here so links stay in one place.
abstract final class Routes {
  static const splash = '/splash';

  // Logged out (RN app/(auth)/)
  static const onboarding = '/onboarding'; // intro slides, the logged-out start
  static const login = '/login';
  static const signup = '/signup';
  static const verifyEmail = '/verify-email'; // ?email=&codeSent=1
  static const verifyOtp = '/verify-otp'; // ?email=&type=<OtpFlow>
  static const forgotPassword = '/forgot-password';
  static const resetPassword = '/reset-password'; // ?email=&otpCode=

  // Signed in, onboarding not finished
  static const permissions = '/permissions';

  // Read-only legal pages, reachable signed in or out (?readOnly=1 from signup)
  static const terms = '/terms';
  static const privacyPolicy = '/privacy-policy';

  // Bottom tabs: same order and labels as RN app/(tabs)/_layout.tsx.
  static const community = '/community'; // "Circles", the landing tab
  static const communityHub = '/community-hub';
  static const communityInvite = '/community-invite';
  static const communityDiscussion = '/community-discussion';
  static String communityHubLocation(String id) => withQuery(communityHub, {'circleId': id});
  static String communityInviteLocation(String token) =>
      withQuery(communityInvite, {'token': token});
  static String communityDiscussionLocation(String circleId, String discussionId) =>
      withQuery(communityDiscussion, {'circleId': circleId, 'discussionId': discussionId});
  static const chatRoom = '/community/chat-room'; // ?roomId=&roomName=, as RN
  static const sports = '/sports';
  static const collab = '/collab';
  static const collabPlaylist = '/collab/playlist'; // ?view=playlists opens that tab
  static const collabPlaylistDetail = '/collab/playlist/detail'; // ?playlistId=
  static const collabLiked = '/collab/playlist/liked';
  static const collabArtist = '/collab/playlist/artist'; // ?artistId=&name=
  static const collabAlbum = '/collab/playlist/album'; // ?albumId=
  static const collabSharedSong = '/collab/playlist/song'; // ?songId=, a shared song link
  static const collabUploadSong = '/collab/playlist/upload'; // pops with the new Track
  static const collabEditLyrics = '/collab/playlist/edit-lyrics'; // ?musicId=&title=
  static const collabRoomBrowser = '/collab/room-browser'; // "Find a room"
  static const collabJoinRoom = '/collab/room-browser/join'; // ?studioId=&code=, an invite link
  static const collabSongList = '/collab/song-list'; // see [pickSongs]
  static const collabSongDetails = '/collab/song-details'; // the full-screen player
  static const collabRoomOverview = '/collab/room-overview'; // see [collabRoomOverviewLocation]
  static const collabLobby = '/collab/lobby'; // see [collabLobbyLocation]
  static const profile = '/profile';
  static const blockedAccounts = '/profile/blocked-accounts';
  // Your own collections, opened from Profile. The same screens as under
  // Collab, kept in this tab's stack so opening one doesn't switch tabs.
  static const profileLiked = '/profile/liked';
  static const profilePlaylist = '/profile/playlist'; // ?playlistId=
  static const settings = '/profile/settings'; // RN app/settings.tsx
  static const securityLogin = '/profile/settings/security';
  static const notificationSettings = '/profile/settings/notifications';
  static const privacySettings = '/profile/settings/privacy';

  // Full-screen, over the tabs (RN root stack routes)
  static const lyricsRecording = '/lyrics-recording'; // see [lyricsRecordingLocation]
  static const myRecordings = '/my-recordings'; // RN app/(collaboration)/my-recordings.tsx
  static const user = '/user'; // ?userId=&username=, RN app/user/[userId].tsx
  static const report = '/report'; // see [reportLocation], RN app/report.tsx
  static const matchRoom = '/match-room'; // see [matchRoomLocation], RN sports/match.tsx

  // Dev tools (debug builds only)
  static const apiCheck = '/dev/api-check';
  static const designSystem = '/dev/design-system';
  static const largeText = '/dev/large-text';

  /// `withQuery(Routes.verifyEmail, {'email': e})` → `/verify-email?email=...`
  static String withQuery(String path, Map<String, String> params) =>
      Uri(path: path, queryParameters: params).toString();

  /// [liveVideoId] when the room is streaming: RN passes `activeVideoId` and
  /// `isLive=true`, and the room shows the stream on top.
  static String chatRoomLocation({
    required String roomId,
    required String roomName,
    String? liveVideoId,
    String? communityAdminId,
    String? circleId,
  }) => withQuery(chatRoom, {
    'roomId': roomId,
    'roomName': roomName,
    if (circleId != null && circleId.isNotEmpty) 'circleId': circleId,
    if (liveVideoId != null && liveVideoId.isNotEmpty) ...{
      'activeVideoId': liveVideoId,
      'isLive': 'true',
    },
    if (communityAdminId != null && communityAdminId.isNotEmpty)
      'communityAdminId': communityAdminId,
  });

  static String collabPlaylistLocation(String playlistId) =>
      withQuery(collabPlaylistDetail, {'playlistId': playlistId});

  static String profilePlaylistLocation(String playlistId) =>
      withQuery(profilePlaylist, {'playlistId': playlistId});

  static String collabArtistLocation(String artistId, String name) =>
      withQuery(collabArtist, {'artistId': artistId, 'name': name});

  static String collabAlbumLocation(String albumId) => withQuery(collabAlbum, {'albumId': albumId});

  static String collabSharedSongLocation(String songId) =>
      withQuery(collabSharedSong, {'songId': songId});

  static String collabEditLyricsLocation(String musicId, String title) =>
      withQuery(collabEditLyrics, {'musicId': musicId, 'title': title});

  /// Params that are null or empty are left out, and with none left there's
  /// no trailing `?`.
  static String _compact(String path, Map<String, String?> params) {
    final kept = {
      for (final MapEntry(:key, :value) in params.entries)
        if (value != null && value.isNotEmpty) key: value,
    };
    return kept.isEmpty ? path : withQuery(path, kept);
  }

  /// The room-ready screen. A room with an [inviteCode] is private. Its songs
  /// go as the push's `extra` (a `List<Track>`), not in the URL.
  static String collabRoomOverviewLocation({
    String? roomId,
    String? inviteCode,
    String? roomName,
  }) => _compact(collabRoomOverview, {
    'roomId': roomId,
    'inviteCode': inviteCode,
    'roomName': roomName,
  });

  /// A room invite. Public rooms have no [code].
  static String collabJoinRoomLocation(String studioId, {String? code}) =>
      _compact(collabJoinRoom, {'studioId': studioId, 'code': code});

  /// RN `lobby.tsx` params. A room with an [inviteCode] is private.
  /// [userRole] is `admin`, `singer` or `listener`.
  static String collabLobbyLocation({
    String? roomId,
    String? songId,
    required String songTitle,
    required String artist,
    String? coverArt,
    String? inviteCode,
    String userRole = 'admin',
  }) => _compact(collabLobby, {
    'roomId': roomId,
    'songId': songId,
    'songTitle': songTitle,
    'artist': artist,
    'coverArt': coverArt,
    'roomType': inviteCode != null && inviteCode.isNotEmpty ? 'private' : 'public',
    'inviteCode': inviteCode,
    'userRole': userRole,
  });

  /// RN `lyrics-recording` params: the karaoke screen. [songId] is set by
  /// whoever picked the song (the host); a joiner leaves it out. Extra songs go
  /// in [queueSongIds], queued once the room is joined.
  static String lyricsRecordingLocation({
    String? studioId,
    String? songId,
    String? keyPassword,
    List<String> queueSongIds = const [],
  }) => _compact(lyricsRecording, {
    'studioId': studioId,
    'songId': songId,
    'keyPassword': keyPassword,
    'queueSongIds': queueSongIds.join(','),
  });

  /// A fixture's match room, on [sideTeamId] if a team's crest was tapped.
  /// Push the [SportFixture] as `extra` so the board draws straight away.
  static String matchRoomLocation(String eventId, {String? sideTeamId}) =>
      _compact(matchRoom, {'eventId': eventId, 'side': sideTeamId});

  /// [username] fills the app bar while the profile loads.
  static String userLocation(String userId, {String? username}) => withQuery(user, {
    'userId': userId,
    if (username != null && username.isNotEmpty) 'username': username,
  });

  /// RN `openReport`. [userId] / [name] / [username] are the person
  /// responsible, offered for blocking afterwards; [preview] is a reported
  /// message's text, cut to 160 characters.
  static String reportLocation({
    required ReportTargetType targetType,
    required String targetId,
    String? userId,
    String? name,
    String? username,
    String? preview,
  }) {
    final excerpt = preview != null && preview.length > _previewMax
        ? '${preview.substring(0, _previewMax).trimRight()}…'
        : preview;
    // Route params are strings; leave the empty ones out.
    return withQuery(report, {
      'targetType': targetType.name,
      'targetId': targetId,
      for (final (key, value) in [
        ('userId', userId),
        ('name', name),
        ('username', username),
        ('preview', excerpt),
      ])
        if (value != null && value.isNotEmpty) key: value,
    });
  }

  static const _previewMax = 160;
}

/// The two flows that share the Verify OTP screen (RN `OtpFlowType`).
abstract final class OtpFlow {
  static const emailVerification = 'email-verification';
  static const forgotPassword = 'forgot-password';
}

/// Where a signed-in user lands, like RN `AUTH_HOME_ROUTE`.
const homeRoute = Routes.community;

/// Routes reachable without a session (RN `app/(auth)/`).
const _publicRoutes = {
  Routes.onboarding,
  Routes.login,
  Routes.signup,
  Routes.verifyEmail,
  Routes.verifyOtp,
  Routes.forgotPassword,
  Routes.resetPassword,
};

/// Open whether or not anyone is signed in. The design-system preview is
/// debug-only, so it works from the login screen too.
final _openRoutes = {Routes.terms, Routes.privacyPolicy, if (kDebugMode) Routes.designSystem};

final routerProvider = Provider<GoRouter>((ref) {
  // go_router re-runs `redirect` whenever this notifier fires.
  final authChanges = ValueNotifier<AuthState>(ref.read(authSessionProvider));
  final introDone = ValueNotifier<bool>(ref.read(splashIntroDoneProvider));
  ref
    ..listen(authSessionProvider, (_, next) => authChanges.value = next)
    ..listen(splashIntroDoneProvider, (_, next) => introDone.value = next)
    ..onDispose(authChanges.dispose)
    ..onDispose(introDone.dispose);

  return GoRouter(
    initialLocation: Routes.splash,
    debugLogDiagnostics: kDebugMode,
    refreshListenable: Listenable.merge([authChanges, introDone]),
    redirect: (context, state) {
      final auth = authChanges.value;
      final location = state.matchedLocation;

      // Stay on the splash until the session is read and the logo intro has played.
      if (auth is AuthUnknown || !introDone.value) {
        return location == Routes.splash ? null : Routes.splash;
      }
      if (_openRoutes.contains(location)) return null;

      // Logged out: the auth screens only; everything else starts at the
      // intro slides, as RN app/index.tsx does.
      if (auth is Unauthenticated) {
        return _publicRoutes.contains(location) ? null : Routes.onboarding;
      }

      // Signed in but onboarding unfinished: hold on the mic step (RN
      // app/index.tsx + the onboarding-route guard in app/_layout.tsx).
      final onboarded = (auth as Authenticated).user.onboardingCompleted;
      if (!onboarded) return location == Routes.permissions ? null : Routes.permissions;

      // Signed in and onboarded: leave splash / auth / permissions for the app,
      // or for a shared link that came in meanwhile.
      if (location == Routes.splash ||
          location == Routes.permissions ||
          _publicRoutes.contains(location)) {
        return ref.read(pendingDeepLinkProvider).take() ?? homeRoute;
      }
      return null;
    },
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(path: Routes.onboarding, builder: (_, _) => const OnboardingIntroScreen()),
      GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(path: Routes.signup, builder: (_, _) => const SignupScreen()),
      GoRoute(
        path: Routes.verifyEmail,
        builder: (_, state) => VerifyEmailScreen(
          email: state.uri.queryParameters['email'] ?? '',
          codeAlreadySent: state.uri.queryParameters['codeSent'] == '1',
        ),
      ),
      GoRoute(
        path: Routes.verifyOtp,
        builder: (_, state) => VerifyOtpScreen(
          email: state.uri.queryParameters['email'] ?? '',
          flow: state.uri.queryParameters['type'] ?? OtpFlow.emailVerification,
        ),
      ),
      GoRoute(path: Routes.forgotPassword, builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(
        path: Routes.resetPassword,
        builder: (_, state) => ResetPasswordScreen(
          email: state.uri.queryParameters['email'] ?? '',
          otpCode: state.uri.queryParameters['otpCode'] ?? '',
        ),
      ),
      GoRoute(path: Routes.permissions, builder: (_, _) => const PermissionsScreen()),
      // Legal pages. `?readOnly=1` (from signup) hides the Agree footer.
      GoRoute(
        path: Routes.terms,
        builder: (_, state) => LegalDocumentScreen(
          doc: LegalDoc.terms,
          readOnly: state.uri.queryParameters['readOnly'] == '1',
        ),
      ),
      GoRoute(
        path: Routes.privacyPolicy,
        builder: (_, state) => LegalDocumentScreen(
          doc: LegalDoc.privacyPolicy,
          readOnly: state.uri.queryParameters['readOnly'] == '1',
        ),
      ),
      GoRoute(
        path: Routes.user,
        builder: (_, state) => UserProfileScreen(
          userId: state.uri.queryParameters['userId'] ?? '',
          username: state.uri.queryParameters['username'],
        ),
      ),
      GoRoute(
        path: Routes.lyricsRecording,
        builder: (_, state) {
          final q = state.uri.queryParameters;
          return LyricsRecordingScreen(
            args: KaraokeArgs(
              studioId: _nonEmpty(q['studioId']),
              songId: _nonEmpty(q['songId']),
              keyPassword: _nonEmpty(q['keyPassword']),
              queueSongIds: (q['queueSongIds'] ?? '')
                  .split(',')
                  .where((id) => id.isNotEmpty)
                  .toList(),
            ),
          );
        },
      ),
      // Over the tabs, so the karaoke screen (also over them) can open it.
      GoRoute(path: Routes.myRecordings, builder: (_, _) => const MyRecordingsScreen()),
      GoRoute(
        path: Routes.report,
        builder: (_, state) {
          final q = state.uri.queryParameters;
          return ReportScreen(
            targetType: q['targetType'] == ReportTargetType.message.name
                ? ReportTargetType.message
                : ReportTargetType.user,
            targetId: q['targetId'] ?? '',
            userId: q['userId'],
            name: q['name'],
            username: q['username'],
            preview: q['preview'],
          );
        },
      ),
      // Over the tabs, as RN hides the tab bar here: it would sit on the mic.
      GoRoute(
        path: Routes.matchRoom,
        builder: (_, state) => MatchRoomScreen(
          eventId: state.uri.queryParameters['eventId'] ?? '',
          preferredTeamId: _nonEmpty(state.uri.queryParameters['side']),
          seed: state.extra is SportFixture ? state.extra! as SportFixture : null,
        ),
      ),
      // Over the tabs too. Pushed inside the Circles branch, the tab bar took
      // space back and resized the globe underneath, which came back malformed.
      GoRoute(
        path: Routes.chatRoom,
        builder: (_, state) {
          final q = state.uri.queryParameters;
          return ChatRoomScreen(
            roomId: q['roomId'] ?? '',
            roomName: q['roomName'] ?? '',
            liveVideoId: q['isLive'] == 'true' ? q['activeVideoId'] : null,
            communityAdminId: q['communityAdminId'] ?? '',
            circleId: q['circleId'],
          );
        },
      ),
      GoRoute(
        path: Routes.communityHub,
        builder: (_, state) =>
            CommunityHubScreen(circleId: state.uri.queryParameters['circleId'] ?? ''),
      ),
      GoRoute(
        path: Routes.communityInvite,
        builder: (_, state) =>
            CommunityInviteScreen(token: state.uri.queryParameters['token'] ?? ''),
      ),
      GoRoute(
        path: Routes.communityDiscussion,
        builder: (_, state) => CommunityDiscussionScreen(
          circleId: state.uri.queryParameters['circleId'] ?? '',
          discussionId: state.uri.queryParameters['discussionId'] ?? '',
        ),
      ),
      if (kDebugMode) GoRoute(path: Routes.apiCheck, builder: (_, _) => const ApiCheckScreen()),
      if (kDebugMode)
        GoRoute(path: Routes.designSystem, builder: (_, _) => const DesignSystemScreen()),
      if (kDebugMode) GoRoute(path: Routes.largeText, builder: (_, _) => const LargeTextScreen()),

      // Not migrated: screens hidden in the RN app (Discover feed, create post,
      // trending, rising stars, AI chat). See the migration plan's scope note.

      // Bottom tabs. Each branch keeps its own navigation stack, so pushing a
      // detail page inside Circles and switching tabs keeps Circles' stack.
      // Nested detail pages go in each GoRoute's `routes:`.
      StatefulShellRoute.indexedStack(
        // Keyed on the branch, not the path: a page pushed over Circles must
        // not change the shell's layout, or the globe under it is resized.
        builder: (_, state, shell) => HomeShell(
          shell: shell,
          location: state.uri.path,
          navOverContent: shell.currentIndex == 0,
        ),
        branches: [
          _tab(Routes.community, const CirclesScreen()),
          _tab(Routes.sports, const SportsScreen()),
          _tab(
            Routes.collab,
            const CollabScreen(),
            routes: [
              GoRoute(
                path: 'playlist',
                builder: (_, state) => PlaylistScreen(
                  initialTab: state.uri.queryParameters['view'] == 'playlists'
                      ? LibraryTab.playlists
                      : LibraryTab.all,
                ),
                routes: [
                  GoRoute(
                    path: 'detail',
                    builder: (_, state) => PlaylistDetailScreen(
                      playlistId: state.uri.queryParameters['playlistId'] ?? '',
                    ),
                  ),
                  GoRoute(path: 'liked', builder: (_, _) => const LikedSongsScreen()),
                  GoRoute(path: 'upload', builder: (_, _) => const UploadSongScreen()),
                  GoRoute(
                    path: 'edit-lyrics',
                    builder: (_, state) => EditLyricsScreen(
                      musicId: state.uri.queryParameters['musicId'] ?? '',
                      title: state.uri.queryParameters['title'],
                    ),
                  ),
                  GoRoute(
                    path: 'artist',
                    builder: (_, state) => ArtistDetailScreen(
                      artistId: state.uri.queryParameters['artistId'] ?? '',
                      artistName: state.uri.queryParameters['name'],
                    ),
                  ),
                  GoRoute(
                    path: 'album',
                    builder: (_, state) =>
                        AlbumDetailScreen(albumId: state.uri.queryParameters['albumId'] ?? ''),
                  ),
                  GoRoute(
                    path: 'song',
                    builder: (_, state) {
                      final songId = state.uri.queryParameters['songId'] ?? '';
                      // Keyed, so a second link loads its own song.
                      return SharedSongScreen(key: ValueKey(songId), songId: songId);
                    },
                  ),
                ],
              ),
              GoRoute(
                path: 'room-browser',
                builder: (_, _) => const RoomBrowserScreen(),
                routes: [
                  GoRoute(
                    path: 'join',
                    builder: (_, state) {
                      final q = state.uri.queryParameters;
                      final studioId = q['studioId'] ?? '';
                      return JoinRoomLinkScreen(
                        key: ValueKey(studioId),
                        studioId: studioId,
                        code: _nonEmpty(q['code']),
                      );
                    },
                  ),
                ],
              ),
              GoRoute(
                path: 'song-list',
                builder: (_, state) => SongListScreen(initial: _tracks(state.extra)),
              ),
              GoRoute(path: 'song-details', builder: (_, _) => const SongDetailsScreen()),
              GoRoute(
                path: 'room-overview',
                builder: (_, state) => RoomOverviewScreen(
                  roomId: state.uri.queryParameters['roomId'],
                  inviteCode: state.uri.queryParameters['inviteCode'],
                  roomName: state.uri.queryParameters['roomName'],
                  songs: _tracks(state.extra),
                ),
              ),
              GoRoute(
                path: 'lobby',
                builder: (_, state) {
                  final q = state.uri.queryParameters;
                  final inviteCode = q['inviteCode'];
                  return LobbyScreen(
                    roomId: q['roomId'],
                    songTitle: q['songTitle'] ?? 'Unknown Song',
                    artist: q['artist'] ?? 'Unknown Artist',
                    coverArt: q['coverArt'] ?? '',
                    isPrivate: q['roomType'] == 'private',
                    inviteCode: inviteCode,
                    userRole: LobbyRole.parse(q['userRole']),
                  );
                },
              ),
            ],
          ),
          _tab(
            Routes.profile,
            const ProfileScreen(),
            routes: [
              GoRoute(path: 'blocked-accounts', builder: (_, _) => const BlockedAccountsScreen()),
              GoRoute(path: 'liked', builder: (_, _) => const LikedSongsScreen()),
              GoRoute(
                path: 'playlist',
                builder: (_, state) =>
                    PlaylistDetailScreen(playlistId: state.uri.queryParameters['playlistId'] ?? ''),
              ),
              GoRoute(
                path: 'settings',
                builder: (_, _) => const SettingsScreen(),
                routes: [
                  GoRoute(path: 'security', builder: (_, _) => const SecurityLoginScreen()),
                  GoRoute(path: 'notifications', builder: (_, _) => const NotificationsScreen()),
                  GoRoute(path: 'privacy', builder: (_, _) => const PrivacyScreen()),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

/// A query parameter that is there and not empty.
String? _nonEmpty(String? value) => value == null || value.isEmpty ? null : value;

/// Songs handed over as a push's `extra`. Gone after a deep link or a restart,
/// so none then.
List<Track> _tracks(Object? extra) => extra is List<Track> ? extra : const [];

StatefulShellBranch _tab(String path, Widget screen, {List<RouteBase> routes = const []}) =>
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: path,
          builder: (_, _) => ScrollToTopOnReselect(tab: path, child: screen),
          routes: routes,
        ),
      ],
    );
