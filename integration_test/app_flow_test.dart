/// The whole app on a device against the dev API: sign in, open a Circle's
/// room, send a message, visit Collab, log out.
///
/// Copy `env/integration.example.json` to `env/integration.json`, fill in a
/// dev account that has finished onboarding and a Circle / room it can post
/// in, start an emulator, then:
///
///     flutter test integration_test --dart-define-from-file=env/integration.json
///
/// `MAPBOX_TOKEN` stays empty there, so Circles is the list, not the globe.
library;

import 'package:chumme/app/env.dart';
import 'package:chumme/features/auth/screens/login_screen.dart';
import 'package:chumme/features/auth/screens/onboarding_intro_screen.dart';
import 'package:chumme/features/collab/screens/collab_screen.dart';
import 'package:chumme/features/community/screens/chat_room_screen.dart';
import 'package:chumme/features/community/screens/circles_screen.dart';
import 'package:chumme/features/community/screens/subcategory_screen.dart';
import 'package:chumme/features/profile/screens/profile_screen.dart';
import 'package:chumme/features/shell/home_shell.dart';
import 'package:chumme/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const _email = String.fromEnvironment('TEST_EMAIL');
const _password = String.fromEnvironment('TEST_PASSWORD');
const _circle = String.fromEnvironment('TEST_CIRCLE');
const _room = String.fromEnvironment('TEST_ROOM');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// Pumps until [finder] shows. Videos and spinners never settle, so
  /// `pumpAndSettle` can't be used.
  Future<void> waitFor(
    WidgetTester tester,
    Finder finder, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final end = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 200));
      if (finder.evaluate().isNotEmpty) return;
    }
    fail('Timed out after ${timeout.inSeconds}s waiting for $finder');
  }

  Finder field(String hint) =>
      find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == hint);

  Finder tab(String label) =>
      find.descendant(of: find.byType(HomeShell), matching: find.text(label)).last;

  Future<void> logOut(WidgetTester tester) async {
    await tester.tap(tab('Profile'));
    await waitFor(tester, find.byType(ProfileScreen));
    await tester.tap(find.bySemanticsLabel('Profile menu'));
    await waitFor(tester, find.text('Log out'));
    await tester.tap(find.text('Log out'));
    // The confirm dialog's own Log out button.
    await waitFor(tester, find.text('Log out?'));
    await tester.tap(find.text('Log out').last);
    await waitFor(tester, find.byType(OnboardingIntroScreen));
  }

  testWidgets('sign in, chat in a Circle, open Collab, log out', (tester) async {
    expect(
      [_email, _password, _circle, _room].every((v) => v.isNotEmpty),
      isTrue,
      reason:
          'Set TEST_EMAIL, TEST_PASSWORD, TEST_CIRCLE and TEST_ROOM (see the top of this file).',
    );
    expect(
      Env.mapboxToken,
      isEmpty,
      reason: 'Run with MAPBOX_TOKEN empty: the globe is not tested.',
    );

    await app.main();
    await waitFor(
      tester,
      find.byWidgetPredicate((w) => w is OnboardingIntroScreen || w is HomeShell),
    );
    // Still signed in from an earlier run.
    if (find.byType(HomeShell).evaluate().isNotEmpty) await logOut(tester);

    // Sign in.
    await tester.tap(find.text('Skip'));
    await waitFor(tester, find.byType(LoginScreen));
    await tester.enterText(field('Email address'), _email);
    await tester.enterText(field('Password'), _password);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(find.text('Login'));
    await waitFor(tester, find.byType(CirclesScreen));

    // A Circle, then one of its rooms.
    await waitFor(tester, find.text(_circle));
    await tester.tap(find.text(_circle));
    await waitFor(tester, find.byType(SubcategoryScreen));
    await waitFor(tester, find.text(_room));
    await tester.tap(find.text(_room));
    await waitFor(tester, find.byType(ChatRoomScreen));

    // Send once the room is joined: the box says so in its hint.
    final message = 'Integration test ${DateTime.now().toIso8601String()}';
    await waitFor(tester, field('Message...'));
    await tester.enterText(field('Message...'), message);
    await tester.tap(find.byTooltip('Send message'));
    await waitFor(tester, find.text(message));
    expect(field('Message...'), findsOneWidget);

    // Back out to the tabs and over to Collab.
    await tester.pageBack();
    await waitFor(tester, find.byType(SubcategoryScreen));
    await tester.pageBack();
    await waitFor(tester, find.byType(HomeShell));
    await tester.tap(tab('Collab'));
    await waitFor(tester, find.byType(CollabScreen));

    await logOut(tester);
  });
}
