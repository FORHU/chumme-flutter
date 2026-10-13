import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/auth_session.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/dev/api_check_screen.dart';
import '../features/dev/design_system_screen.dart';
import '../features/shell/home_shell.dart';
import '../features/shell/placeholder_tab.dart';
import '../features/shell/splash_screen.dart';

/// Route paths. Add new ones here so links stay in one place.
abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';

  // Bottom tabs: same order and labels as RN app/(tabs)/_layout.tsx.
  static const community = '/community'; // "Circles", the landing tab
  static const sports = '/sports';
  static const collab = '/collab';
  static const profile = '/profile';

  // Hidden in RN's tab bar (`href: null`) but still reachable by link.
  static const discover = '/discover';
  static const aiChat = '/ai-chat';

  // Dev tools (debug builds only)
  static const apiCheck = '/dev/api-check';
  static const designSystem = '/dev/design-system';
}

/// Where a signed-in user lands, like RN `AUTH_HOME_ROUTE`.
const homeRoute = Routes.community;

/// Routes reachable without a session. Add onboarding (intro), signup,
/// verify-email, verify-otp, forgot-password, reset-password, and the read-only
/// terms / privacy-policy pages here on Day 4.
const _publicRoutes = {Routes.login};

/// Open whether or not anyone is signed in, so the design-system preview works
/// from the login screen too. Debug builds only.
const _openRoutes = {if (kDebugMode) Routes.designSystem};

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
      if (_openRoutes.contains(location)) return null;

      final isPublic = _publicRoutes.contains(location);
      if (auth is Unauthenticated) return isPublic ? null : Routes.login;

      // Authenticated: leave splash / login for the app.
      // TODO(Day 5): if !user.onboardingCompleted, send to /permissions first (RN app/index.tsx).
      if (location == Routes.splash || isPublic) return homeRoute;
      return null;
    },
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
      if (kDebugMode) GoRoute(path: Routes.apiCheck, builder: (_, _) => const ApiCheckScreen()),
      if (kDebugMode)
        GoRoute(path: Routes.designSystem, builder: (_, _) => const DesignSystemScreen()),

      // Hidden screens: full-screen, outside the tab bar.
      GoRoute(
        path: Routes.discover,
        builder: (_, _) => const PlaceholderTab(title: 'Discover', when: 'Day 8'),
      ),
      GoRoute(
        path: Routes.aiChat,
        builder: (_, _) => const PlaceholderTab(title: 'Chumme AI', when: 'Day 10'),
      ),

      // Bottom tabs. Each branch keeps its own navigation stack, so pushing a
      // detail page inside Circles and switching tabs keeps Circles' stack.
      // Feature screens replace the PlaceholderTab builders; nested detail
      // pages go in each GoRoute's `routes:`.
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => HomeShell(shell: shell),
        branches: [
          _tab(Routes.community, const PlaceholderTab(title: 'Circles', when: 'Day 9')),
          _tab(Routes.sports, const PlaceholderTab(title: 'Sports', when: 'Sprint 4')),
          _tab(Routes.collab, const PlaceholderTab(title: 'Collab', when: 'Sprint 2')),
          _tab(Routes.profile, const PlaceholderTab(title: 'Profile', when: 'Day 7')),
        ],
      ),
    ],
  );
});

StatefulShellBranch _tab(String path, Widget screen) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: (_, _) => screen)],
);
