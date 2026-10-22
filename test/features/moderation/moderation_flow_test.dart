import 'dart:async';

import 'package:chumme/app/router.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/widgets/widgets.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
import 'package:chumme/features/moderation/data/moderation_models.dart';
import 'package:chumme/features/moderation/data/moderation_repository.dart';
import 'package:chumme/features/moderation/screens/blocked_accounts_screen.dart';
import 'package:chumme/features/moderation/screens/report_screen.dart';
import 'package:chumme/features/profile/data/profile_models.dart';
import 'package:chumme/features/profile/data/profile_repository.dart';
import 'package:chumme/features/profile/screens/profile_screen.dart';
import 'package:chumme/features/profile/screens/user_profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../collab/fakes.dart' show InMemoryLikedSongsStore;
import 'fakes.dart';

const me = AppUser(id: 'me', email: 'me@x.y', username: 'mina', name: 'Mina Park');
const lena = PublicProfile(id: 'u2', username: 'lena', name: 'Lena Cho');

/// Signed in as [me] without touching storage; [signOut] just records it.
class FakeAuthSession extends AuthSession {
  bool signedOut = false;

  @override
  AuthState build() => const Authenticated(me);

  @override
  Future<void> refreshUser() async {}

  @override
  Future<void> signOut() async {
    signedOut = true;
    state = const Unauthenticated();
  }
}

void main() {
  late FakeModerationRepository moderation;
  late FakeProfileRepository profiles;
  late FakeAuthSession session;

  void setUpFakes({List<BlockedUser> blocked = const [], List<PostPage>? lenaPosts}) {
    moderation = FakeModerationRepository(blocked: blocked);
    profiles = FakeProfileRepository(
      users: {lena.id: lena},
      pages: {
        lena.id:
            lenaPosts ??
            const [
              PostPage(
                posts: [
                  ProfilePost(id: 'p1'),
                  ProfilePost(id: 'p2', isVideo: true),
                ],
                page: 0,
                hasMore: false,
              ),
            ],
      },
    );
    session = FakeAuthSession();
  }

  /// The routes this feature adds, without the auth guard and shell.
  Future<GoRouter> pump(WidgetTester tester, String initial) async {
    final router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(
          path: Routes.profile,
          builder: (_, _) => const ProfileScreen(),
          routes: [
            GoRoute(path: 'blocked-accounts', builder: (_, _) => const BlockedAccountsScreen()),
          ],
        ),
        GoRoute(path: Routes.community, builder: (_, _) => const Text('Circles tab')),
        GoRoute(
          path: Routes.user,
          builder: (_, s) => UserProfileScreen(
            userId: s.uri.queryParameters['userId'] ?? '',
            username: s.uri.queryParameters['username'],
          ),
        ),
        GoRoute(
          path: Routes.report,
          builder: (_, s) {
            final q = s.uri.queryParameters;
            return ReportScreen(
              targetType: q['targetType'] == 'message'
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
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          moderationRepositoryProvider.overrideWithValue(moderation),
          profileRepositoryProvider.overrideWithValue(profiles),
          authSessionProvider.overrideWith(() => session),
          likedSongsStoreProvider.overrideWithValue(InMemoryLikedSongsStore()),
        ],
        child: MaterialApp.router(theme: buildChummeTheme(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  Finder button(String label) => find.widgetWithText(TextButton, label);

  /// The report form is taller than the test screen.
  Future<void> scrollTo(WidgetTester tester, Finder finder) => tester.scrollUntilVisible(
    finder,
    150,
    scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first,
  );

  group('report', () {
    String reportOn({ReportTargetType type = ReportTargetType.user, String? preview}) =>
        Routes.reportLocation(
          targetType: type,
          targetId: type == ReportTargetType.user ? lena.id : 'm1',
          userId: lena.id,
          name: lena.name,
          username: lena.username,
          preview: preview,
        );

    testWidgets('submit waits for a reason, then offers to block', (tester) async {
      setUpFakes();
      await pump(tester, reportOn());

      expect(find.text('Why are you reporting this account?'), findsOneWidget);
      expect(find.textContaining('@lena won’t know it was you'), findsOneWidget);
      await tester.tap(find.text('Submit report'));
      await tester.pump();
      expect(moderation.calls, isEmpty, reason: 'no reason chosen yet');
      expect(find.byType(TextField), findsNothing, reason: 'details appear with a reason');

      await scrollTo(tester, find.text('Self-harm or suicide'));
      await tester.tap(find.text('Self-harm or suicide'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byType(TextField));
      await tester.enterText(find.byType(TextField), '  posted worrying things  ');
      await tester.tap(find.text('Submit report'));
      await tester.pumpAndSettle();

      expect(moderation.calls.first, 'report user u2 self_harm posted worrying things');
      expect(find.text('Thanks for letting us know'), findsOneWidget);
      expect(find.text('Block @lena?'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Block'));
      await tester.pumpAndSettle();
      expect(find.text('Block @lena?'), findsNWidgets(2), reason: 'card title and dialog');
      await tester.tap(button('Block'));
      await tester.pumpAndSettle();

      expect(moderation.calls.last, 'block u2');
      expect(find.text('@lena is blocked'), findsOneWidget);
      expect(find.text('@lena blocked'), findsOneWidget, reason: 'snackbar');
    });

    testWidgets('a reported message is quoted; a failed send stays on the form', (tester) async {
      setUpFakes();
      moderation.failWith = apiError('Too many reports');
      await pump(tester, reportOn(type: ReportTargetType.message, preview: 'buy followers here'));

      expect(find.text('Why are you reporting this message?'), findsOneWidget);
      expect(find.text('buy followers here'), findsOneWidget);
      await tester.tap(find.text('Spam or scam'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit report'));
      await tester.pumpAndSettle();

      expect(moderation.calls.where((c) => c.startsWith('report')), ['report message m1 spam']);
      expect(find.text('Report not sent. Too many reports'), findsOneWidget);
      expect(find.text('Thanks for letting us know'), findsNothing);
    });

    testWidgets('closing with details typed asks before discarding them', (tester) async {
      setUpFakes();
      final router = await pump(tester, Routes.profile);
      unawaited(router.push(reportOn()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Hate speech'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'slurs in chat');
      await tester.pump();
      await tester.tap(find.byTooltip('Cancel report'));
      await tester.pumpAndSettle();

      expect(find.text('Discard report?'), findsOneWidget);
      await tester.tap(button('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('slurs in chat'), findsOneWidget);

      await tester.tap(find.byTooltip('Cancel report'));
      await tester.pumpAndSettle();
      await tester.tap(button('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(moderation.calls.where((c) => c.startsWith('report')), isEmpty);
    });
  });

  group('user page', () {
    testWidgets('shows the profile and posts; ⋯ blocks and hides the posts', (tester) async {
      setUpFakes();
      await pump(tester, Routes.userLocation(lena.id));

      expect(find.text('Lena Cho'), findsOneWidget);
      expect(find.text('@lena'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.bySemanticsLabel('Video post'), findsOneWidget);

      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Report @lena'), findsOneWidget);
      await tester.tap(find.text('Block @lena'));
      await tester.pumpAndSettle();
      await tester.tap(button('Block'));
      await tester.pumpAndSettle();

      expect(moderation.calls, contains('block u2'));
      expect(find.text('You blocked @lena'), findsOneWidget);
      expect(find.bySemanticsLabel('Video post'), findsNothing);

      await tester.tap(find.text('Unblock'));
      await tester.pumpAndSettle();
      await tester.tap(button('Unblock'));
      await tester.pumpAndSettle();
      expect(moderation.calls.last, 'unblock u2');
      expect(find.bySemanticsLabel('Video post'), findsOneWidget);
    });

    testWidgets('Report from the menu opens the report screen for the account', (tester) async {
      setUpFakes();
      await pump(tester, Routes.userLocation(lena.id));
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Report @lena'));
      await tester.pumpAndSettle();
      expect(find.text('Why are you reporting this account?'), findsOneWidget);
    });

    testWidgets('more pages pending reads "20+"', (tester) async {
      setUpFakes(
        lenaPosts: [
          PostPage(
            posts: [for (var i = 0; i < 20; i++) ProfilePost(id: 'p$i')],
            page: 0,
            hasMore: true,
          ),
        ],
      );
      await pump(tester, Routes.userLocation(lena.id));
      expect(find.text('20+'), findsOneWidget);
    });

    testWidgets('a missing account says so; your own page has no menu', (tester) async {
      setUpFakes();
      final router = await pump(tester, Routes.userLocation('ghost'));
      expect(find.text('User not found'), findsOneWidget);

      router.go(Routes.userLocation(me.id));
      await tester.pumpAndSettle();
      expect(find.text('This is how others see your profile'), findsOneWidget);
      expect(find.byTooltip('More options'), findsNothing);
    });
  });

  group('blocked accounts', () {
    testWidgets('lists them; Unblock asks, then removes the row', (tester) async {
      setUpFakes(
        blocked: const [
          BlockedUser(id: 'u2', username: 'lena', name: 'Lena Cho'),
          BlockedUser(id: 'u3', username: 'spammy'),
        ],
      );
      await pump(tester, Routes.blockedAccounts);

      expect(find.text('2 BLOCKED ACCOUNTS'), findsOneWidget);
      expect(find.text('Lena Cho'), findsOneWidget);
      expect(find.text('@lena'), findsOneWidget);
      expect(find.text('spammy'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Unblock Lena Cho'));
      await tester.pumpAndSettle();
      expect(find.text('Unblock @lena?'), findsOneWidget);
      await tester.tap(button('Unblock'));
      await tester.pumpAndSettle();

      expect(moderation.calls, contains('unblock u2'));
      expect(find.text('Lena Cho'), findsNothing);
      expect(find.text('1 BLOCKED ACCOUNT'), findsOneWidget);
    });

    testWidgets('empty, and a failed load offers a retry', (tester) async {
      setUpFakes();
      moderation.failWith = apiError('offline');
      await pump(tester, Routes.blockedAccounts);
      expect(find.text('Couldn’t load blocked accounts'), findsOneWidget);

      moderation.failWith = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('No blocked accounts'), findsOneWidget);
    });
  });

  group('profile tab', () {
    /// The page's own scroller, not the playlist shelf's.
    final page = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );

    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(
        find.byWidgetPredicate((w) => w is ChummeIconButton && w.semanticLabel == 'Profile menu'),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('identity, blocked count, and the way into the list', (tester) async {
      setUpFakes(
        blocked: const [BlockedUser(id: 'u3', username: 'spammy')],
      );
      await pump(tester, Routes.profile);

      expect(find.text('Mina Park'), findsOneWidget);
      expect(find.text('@mina'), findsOneWidget);
      // Level card, from the placeholder tally.
      expect(find.text('LVL 5'), findsOneWidget);
      expect(find.text('Regular'), findsOneWidget);
      expect(find.text('300 / 500 XP'), findsOneWidget);
      expect(find.text('200 XP to Level 6'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('TAKES'), 100, scrollable: page);
      expect(find.bySemanticsLabel('14 takes, 350 XP'), findsOneWidget);
      expect(find.textContaining('Sample numbers'), findsOneWidget);

      // Account things live in the menu, not on the page.
      expect(find.text('Blocked accounts'), findsNothing);
      expect(find.text('Log out'), findsNothing);
      await openMenu(tester);
      expect(
        find.descendant(
          of: find.widgetWithText(ChummeListRow, 'Blocked accounts'),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Blocked accounts'));
      await tester.pumpAndSettle();
      expect(find.byType(BlockedAccountsScreen), findsOneWidget);
    });

    testWidgets('View public profile opens your user page', (tester) async {
      setUpFakes();
      await pump(tester, Routes.profile);
      await openMenu(tester);
      await tester.tap(find.text('View public profile'));
      await tester.pumpAndSettle();
      expect(find.text('This is how others see your profile'), findsOneWidget);
    });

    testWidgets('Log out asks first', (tester) async {
      setUpFakes();
      await pump(tester, Routes.profile);

      await openMenu(tester);
      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();
      expect(find.text('Log out?'), findsOneWidget);
      await tester.tap(button('Cancel'));
      await tester.pumpAndSettle();
      expect(session.signedOut, isFalse);

      await openMenu(tester);
      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Log out').last);
      await tester.pumpAndSettle();
      expect(session.signedOut, isTrue);
    });
  });
}
