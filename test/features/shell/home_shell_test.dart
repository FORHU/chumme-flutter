import 'package:chumme/app/router.dart';
import 'package:chumme/core/permissions/notification_permission.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/shell/home_shell.dart';
import 'package:chumme/features/shell/tab_reselect.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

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

/// A long list that brings no controller, as the Collab and Profile tabs.
Widget _rows(String tab) => ListView(
  children: [for (var i = 0; i < 60; i++) SizedBox(height: 60, child: Text('$tab row $i'))],
);

void main() {
  Future<GoRouter> pump(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: Routes.collab,
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, state, shell) => HomeShell(shell: shell, location: state.uri.path),
          branches: [
            for (final root in HomeShell.tabRoots)
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: root,
                    builder: (_, _) => ScrollToTopOnReselect(tab: root, child: _rows(root)),
                    routes: [GoRoute(path: 'detail', builder: (_, _) => const Text('Detail page'))],
                  ),
                ],
              ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [notificationPermissionProvider.overrideWithValue(_NoPrompt())],
        child: MaterialApp.router(theme: buildChummeTheme(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  double offset(WidgetTester tester) =>
      tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;

  testWidgets('tapping the open tab scrolls its list back to the top', (tester) async {
    await pump(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(offset(tester), greaterThan(0));

    await tester.tap(find.text('Collab'));
    await tester.pumpAndSettle();
    expect(offset(tester), 0);
  });

  testWidgets('on a page pushed in the tab, the tap goes back to its root first', (tester) async {
    final router = await pump(tester);
    router.go('${Routes.collab}/detail');
    await tester.pumpAndSettle();
    expect(find.text('Detail page'), findsOneWidget);

    await tester.tap(find.text('Collab'));
    await tester.pumpAndSettle();
    expect(find.text('Detail page'), findsNothing);
    expect(find.text('${Routes.collab} row 0'), findsOneWidget);
  });

  testWidgets('tapping another tab only switches to it', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Sports'));
    await tester.pumpAndSettle();
    expect(find.text('${Routes.sports} row 0'), findsOneWidget);
  });
}
