import 'package:chumme/app/router.dart';
import 'package:chumme/app/theme_mode_provider.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/collab/data/music_repository.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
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

class _MemoryThemeStorage implements ThemeModeStorage {
  _MemoryThemeStorage([this.saved]);

  ThemeMode? saved;

  @override
  Future<ThemeMode?> read() async => saved;

  @override
  Future<void> write(ThemeMode mode) async => saved = mode;
}

void main() {
  Future<void> pump(WidgetTester tester, _MemoryThemeStorage storage) async {
    final router = GoRouter(
      initialLocation: Routes.profile,
      routes: [GoRoute(path: Routes.profile, builder: (_, _) => const ProfileScreen())],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_FakeAuthSession.new),
          likedSongsStoreProvider.overrideWithValue(InMemoryLikedSongsStore()),
          moderationRepositoryProvider.overrideWithValue(FakeModerationRepository()),
          musicRepositoryProvider.overrideWithValue(FakeMusicRepository()),
          themeModeStorageProvider.overrideWithValue(storage),
        ],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp.router(
            theme: buildChummeTheme(brightness: Brightness.light),
            darkTheme: buildChummeTheme(),
            themeMode: ref.watch(themeModeProvider),
            // The ambient background drifts forever otherwise.
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            routerConfig: router,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Brightness brightness(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(ProfileScreen))).brightness;

  testWidgets('starts dark, and the sun button switches to light and back', (tester) async {
    final storage = _MemoryThemeStorage();
    await pump(tester, storage);
    expect(brightness(tester), Brightness.dark);

    await tester.tap(find.bySemanticsLabel('Switch to light mode'));
    await tester.pumpAndSettle();
    expect(brightness(tester), Brightness.light);
    expect(
      Theme.of(tester.element(find.byType(ProfileScreen))).scaffoldBackgroundColor,
      ChummeTheme.light.colors.bgApp,
    );
    expect(storage.saved, ThemeMode.light);

    await tester.tap(find.bySemanticsLabel('Switch to dark mode'));
    await tester.pumpAndSettle();
    expect(brightness(tester), Brightness.dark);
    expect(storage.saved, ThemeMode.dark);
  });

  testWidgets('a saved light pick is restored on launch', (tester) async {
    await pump(tester, _MemoryThemeStorage(ThemeMode.light));
    expect(brightness(tester), Brightness.light);
    expect(find.bySemanticsLabel('Switch to dark mode'), findsOneWidget);
  });
}
