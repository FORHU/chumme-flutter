import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/auth_session.dart';
import '../core/logging/logger.dart';
import '../ds/toast.dart';
import '../features/shell/splash_screen.dart';
import 'router.dart';

/// The scheme of the links both apps share. RN `app.json` `scheme`.
const linkScheme = 'chumme';

/// Where a shared link opens, or null when this version has nothing for it.
///
/// Reads the links RN shares, which are what Flutter shares too:
/// - `chumme://album/<id>` and `chumme://song/<id>`, from a track's Share
/// - `chumme://collaboration/join-private-room?studioId=…&code=…`, a room
///   invite (no `code` for a public room)
/// - `chumme://lyrics-recording?studioId=…&keyPassword=…`, RN's invite from
///   inside a room
///
/// The first part of the path is the host of a `chumme://` link. With an empty
/// host (`chumme:///album/1`, which RN can produce) it's the first segment.
String? deepLinkLocation(Uri uri) {
  if (uri.scheme != linkScheme) return null;
  final parts = [if (uri.host.isNotEmpty) uri.host, ...uri.pathSegments.where((s) => s.isNotEmpty)];
  final q = uri.queryParameters;
  return switch (parts) {
    ['album', final id] => Routes.collabAlbumLocation(id),
    ['song', final id] => Routes.collabSharedSongLocation(id),
    ['circle', final id] => Routes.communityHubLocation(id),
    ['circle-invite', final token] when RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(token) =>
      Routes.communityInviteLocation(token),
    ['collaboration', 'join-private-room'] => _joinRoom(q['studioId'], q['code']),
    ['lyrics-recording'] => _joinRoom(q['studioId'], q['keyPassword']),
    _ => null,
  };
}

String? _joinRoom(String? studioId, String? code) => studioId == null || studioId.isEmpty
    ? null
    : Routes.collabJoinRoomLocation(studioId, code: code);

/// A link that came in when the app couldn't open it yet. The router takes it
/// on the way into the app (past the splash, signed in, onboarded), and
/// [DeepLinks] once the user leaves the room they were in.
final pendingDeepLinkProvider = Provider((_) => PendingDeepLink());

class PendingDeepLink {
  String? _location;

  bool get isHeld => _location != null;

  /// Replaces any link held before: the latest tap wins.
  void hold(String location) => _location = location;

  /// The held link, which is then let go, so it opens once.
  String? take() {
    final location = _location;
    _location = null;
    return location;
  }
}

/// The link that launched the app, then each one tapped while it runs.
final appLinksProvider = Provider<Stream<Uri>>((_) => AppLinks().uriLinkStream);

/// Opens shared links. Watched by the app root, so it listens from launch.
final deepLinksProvider = Provider<DeepLinks>((ref) {
  final links = DeepLinks(
    router: ref.watch(routerProvider),
    pending: ref.watch(pendingDeepLinkProvider),
    // The router's gate into the app.
    canEnterApp: () {
      final auth = ref.read(authSessionProvider);
      return ref.read(splashIntroDoneProvider) &&
          auth is Authenticated &&
          auth.user.onboardingCompleted;
    },
  );
  final subscription = ref
      .watch(appLinksProvider)
      .listen(links.open, onError: (Object e) => Log.warn('[DeepLinks] Unreadable link: $e'));
  ref.onDispose(() {
    unawaited(subscription.cancel());
    links.dispose();
  });
  return links;
});

/// Opens a link right away when it can. Until the user is in the app, the
/// router opens it on the way in. In a room, it waits for the user to leave:
/// leaving can close the host's room, and the karaoke screen asks first.
class DeepLinks {
  DeepLinks({required this._router, required this._pending, required this._canEnterApp}) {
    _router.routerDelegate.addListener(_onRouteChanged);
  }

  final GoRouter _router;
  final PendingDeepLink _pending;
  final bool Function() _canEnterApp;

  void open(Uri uri) {
    final location = deepLinkLocation(uri);
    if (location == null) {
      Log.info('[DeepLinks] Nothing opens $uri');
      return;
    }
    openLocation(location);
  }

  /// Opens an in-app [location], e.g. from a tapped push notification, with
  /// the same waiting as a link: until the user is in the app, and out of a room.
  void openLocation(String location) {
    if (!_canEnterApp()) {
      _pending.hold(location);
      return;
    }
    if (_inRoom) {
      _pending.hold(location);
      _say('That link opens when you leave the room.');
      return;
    }
    _router.go(location);
  }

  void dispose() => _router.routerDelegate.removeListener(_onRouteChanged);

  /// The karaoke screen is open, maybe under My Recordings.
  bool get _inRoom => _router.routerDelegate.currentConfiguration.matches.any(
    (m) => m.matchedLocation == Routes.lyricsRecording,
  );

  void _onRouteChanged() {
    if (!_pending.isHeld || !_canEnterApp() || _inRoom) return;
    final location = _pending.take()!;
    // Not from inside the navigation that's telling us about itself.
    scheduleMicrotask(() => _router.go(location));
  }

  void _say(String message) {
    final context = _router.routerDelegate.navigatorKey.currentContext;
    if (context == null) return;
    showChummeToast(context, message);
  }
}
