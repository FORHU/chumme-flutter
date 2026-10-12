import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/auth_session.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/dev/api_check_screen.dart';
import '../features/shell/home_shell.dart';
import '../features/shell/placeholder_tab.dart';
import '../features/shell/splash_screen.dart';

/// Route paths. Add new ones here so links stay in one place.
abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';

  // Tabs (bottom navigation)
  static const home = '/home';
  static const discover = '/discover';
  static const community = '/community';
  static const aiChat = '/ai-chat';
  static const profile = '/profile';

  // Dev tools (debug builds only)
  static const apiCheck = '/dev/api-check';
}

/// Routes reachable without a session. Add signup, verify-email, verify-otp,
/// forgot-password, reset-password here on Day 4.
const _publicRoutes = {Routes.login};

final routerProvider = Provider<GoRouter>((ref) {
  // go_router re-runs `redirect` whenever this notifier fires.
  final authChanges = ValueNotifier<AuthState>(ref.read(authSessionProvider));
  ref
    ..listen(authSessionProvider, (_, next) => authChanges.value = next)
    ..onDispose(authChanges.dispose);

  return GoRouter(
    initialLocation: Routes.splash,
    debugLogDiagnostics: kDebugMode,
    refreshListenable: authChanges,
    redirect: (context, state) {
      final auth = authChanges.value;
      final location = state.matchedLocation;

      if (auth is AuthUnknown) return location == Routes.splash ? null : Routes.splash;

      final isPublic = _publicRoutes.contains(location);
      if (auth is Unauthenticated) return isPublic ? null : Routes.login;

      // Authenticated: leave splash / login for the app.
      if (location == Routes.splash || isPublic) return Routes.home;
      return null;
    },
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
      if (kDebugMode) GoRoute(path: Routes.apiCheck, builder: (_, _) => const ApiCheckScreen()),

      // Bottom tabs. Each branch keeps its own navigation stack, so pushing a
      // detail page inside Discover and switching tabs keeps Discover's stack.
      // Feature screens replace the PlaceholderTab builders; nested detail
      // pages go in each GoRoute's `routes:`.
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.home,
                builder: (_, _) => const PlaceholderTab(title: 'Home', day: 6),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.discover,
                builder: (_, _) => const PlaceholderTab(title: 'Discover', day: 8),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.community,
                builder: (_, _) => const PlaceholderTab(title: 'Community', day: 9),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.aiChat,
                builder: (_, _) => const PlaceholderTab(title: 'AI Chat', day: 10),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.profile,
                builder: (_, _) => const PlaceholderTab(title: 'Profile', day: 7),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
