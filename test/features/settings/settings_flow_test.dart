import 'dart:async';
import 'dart:convert';

import 'package:chumme/app/router.dart';
import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/permissions/notification_permission.dart';
import 'package:chumme/core/storage/token_storage.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/moderation/data/moderation_repository.dart';
import 'package:chumme/features/settings/data/account_repository.dart';
import 'package:chumme/features/collab/data/music_models.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
import 'package:chumme/features/collab/widgets/karaoke/karaoke_tour.dart';
import 'package:chumme/features/settings/data/app_version.dart';
import 'package:chumme/features/settings/data/data_export.dart';
import 'package:chumme/features/settings/data/device_settings.dart';
import 'package:chumme/features/settings/legal/legal_acceptance.dart';
import 'package:chumme/features/settings/legal/legal_document_screen.dart';
import 'package:chumme/features/settings/screens/notifications_screen.dart';
import 'package:chumme/features/settings/screens/privacy_screen.dart';
import 'package:chumme/features/settings/screens/security_login_screen.dart';
import 'package:chumme/features/settings/screens/settings_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../moderation/fakes.dart';

const me = AppUser(id: 'me', email: 'mina@x.y', username: 'mina', name: 'Mina Park');

class FakeAuthSession extends AuthSession {
  bool signedOut = false;
  int refreshes = 0;

  @override
  AuthState build() => const Authenticated(me);

  @override
  Future<void> refreshUser() async => refreshes++;

  @override
  Future<void> signOut() async {
    signedOut = true;
    state = const Unauthenticated();
  }
}

class MemorySettingsStore implements SettingsStore {
  final saved = <String, Map<String, dynamic>>{};
  bool failWrites = false;

  @override
  Future<Map<String, dynamic>?> read(String key) async => saved[key];

  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    if (failWrites) throw Exception('disk full');
    saved[key] = value;
  }
}

class MemoryAcceptanceStorage implements LegalAcceptanceStorage {
  final saved = <LegalDoc, LegalAcceptance>{};

  @override
  Future<LegalAcceptance?> read(LegalDoc doc) async => saved[doc];

  @override
  Future<void> write(LegalDoc doc, LegalAcceptance acceptance) async => saved[doc] = acceptance;
}

/// The system's notification switch; [allow] turns it on.
class FakeNotificationPermission implements NotificationPermission {
  bool granted = true;
  int allows = 0;

  @override
  Future<bool> isGranted() async => granted;

  @override
  Future<void> requestOnce() async {}

  @override
  Future<void> markRequested() async {}

  @override
  Future<bool> allow() async {
    allows++;
    return granted = true;
  }
}

/// Records calls; codes other than 123456 are rejected.
class FakeAccountRepository extends AccountRepository {
  FakeAccountRepository() : super(Dio(), TokenStorage());

  final calls = <String>[];

  void _checkCode(String code) {
    if (code != '123456') {
      throw ApiException(message: 'That code is wrong', kind: ApiErrorKind.server);
    }
  }

  @override
  Future<String?> requestPasswordChange(String currentPassword) async {
    calls.add('request-password $currentPassword');
    if (currentPassword == 'wrong') {
      throw ApiException(
        message: 'Your current password is incorrect',
        kind: ApiErrorKind.server,
        statusCode: 401,
      );
    }
    return 'mina@x.y';
  }

  @override
  Future<void> confirmPasswordChange({
    required String currentPassword,
    required String otpCode,
    required String newPassword,
  }) async {
    calls.add('confirm-password $otpCode $newPassword');
    _checkCode(otpCode);
  }

  @override
  Future<String?> requestEmailChange(String email) async {
    calls.add('request-email $email');
    return email;
  }

  @override
  Future<String?> confirmEmailChange(String otpCode) async {
    calls.add('confirm-email $otpCode');
    _checkCode(otpCode);
    return null;
  }

  @override
  Future<void> cancelEmailChange() async => calls.add('cancel-email');

  @override
  Future<void> updateUsername(String username) async => calls.add('username $username');

  @override
  Future<void> deleteAccount() async => calls.add('delete');
}

/// Keeps what would be written and shared; [shareable] false is a device
/// with no share sheet. Finishes only when [done] completes.
class FakeDataExporter implements DataExporter {
  final saves = <(String, String)>[];
  bool shareable = true;
  Completer<void> done = Completer()..complete();

  @override
  Future<ExportResult> save(String fileName, String json, {Rect? origin}) async {
    saves.add((fileName, json));
    await done.future;
    return (fileName: fileName, shared: shareable, path: '/tmp/$fileName');
  }
}

/// One liked song, without the server or storage.
class FakeLikedSongs extends LikedSongs {
  @override
  List<Track> build() => const [Track(id: 's1', title: '500 Miles', durationSeconds: 182)];
}

void main() {
  late FakeAuthSession session;
  late MemorySettingsStore store;
  late MemoryAcceptanceStorage acceptances;
  late FakeAccountRepository account;
  late FakeNotificationPermission notifications;
  late FakeDataExporter exporter;

  Future<void> pump(WidgetTester tester, String initial, {bool notificationsAllowed = true}) async {
    notifications = FakeNotificationPermission()..granted = notificationsAllowed;
    session = FakeAuthSession();
    store = MemorySettingsStore();
    acceptances = MemoryAcceptanceStorage();
    account = FakeAccountRepository();
    exporter = FakeDataExporter();
    final router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(
          path: Routes.settings,
          builder: (_, _) => const SettingsScreen(),
          routes: [
            GoRoute(path: 'security', builder: (_, _) => const SecurityLoginScreen()),
            GoRoute(path: 'notifications', builder: (_, _) => const NotificationsScreen()),
            GoRoute(path: 'privacy', builder: (_, _) => const PrivacyScreen()),
          ],
        ),
        GoRoute(path: Routes.blockedAccounts, builder: (_, _) => const Text('Blocked list')),
        GoRoute(
          path: Routes.terms,
          builder: (_, s) => LegalDocumentScreen(
            doc: LegalDoc.terms,
            readOnly: s.uri.queryParameters['readOnly'] == '1',
          ),
        ),
        GoRoute(
          path: Routes.privacyPolicy,
          builder: (_, _) => const LegalDocumentScreen(doc: LegalDoc.privacyPolicy),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(() => session),
          settingsStoreProvider.overrideWithValue(store),
          legalAcceptanceStorageProvider.overrideWithValue(acceptances),
          accountRepositoryProvider.overrideWithValue(account),
          moderationRepositoryProvider.overrideWithValue(FakeModerationRepository()),
          notificationPermissionProvider.overrideWithValue(notifications),
          appVersionProvider.overrideWithValue(const AsyncData('1.0.0 (1)')),
          dataExporterProvider.overrideWithValue(exporter),
          likedSongsProvider.overrideWith(FakeLikedSongs.new),
        ],
        child: MaterialApp.router(theme: buildChummeTheme(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(TextButton, label);

  testWidgets('Settings lists the four areas and opens each', (tester) async {
    await pump(tester, Routes.settings);
    for (final (row, title) in [
      ('Security & Login', 'Security & Login'),
      ('Notifications', 'Notifications'),
      ('Privacy', 'Privacy'),
      ('Terms of Service', 'Chumme Terms and Conditions'),
      ('Privacy Policy', 'Chumme Privacy Policy'),
    ]) {
      await tester.tap(find.text(row));
      await tester.pumpAndSettle();
      expect(find.text(title), findsWidgets, reason: row);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('App Tutorial forgets the karaoke tours were seen', (tester) async {
    SharedPreferences.setMockInitialValues({
      for (final tour in KaraokeTour.values) tour.prefsKey: true,
      'other': true,
    });
    await pump(tester, Routes.settings);
    await tester.scrollUntilVisible(find.text('App Tutorial'), 200);
    await tester.tap(find.text('App Tutorial'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    for (final tour in KaraokeTour.values) {
      expect(prefs.getBool(tour.prefsKey), isNull, reason: tour.name);
    }
    expect(prefs.getBool('other'), isTrue, reason: 'only the tours');
    expect(find.textContaining('The tour will show the next time'), findsOneWidget);
  });

  testWidgets('Settings shows the app version', (tester) async {
    await pump(tester, Routes.settings);
    expect(find.text('Version 1.0.0 (1)'), findsOneWidget);
  });

  group('legal', () {
    testWidgets('agreeing records the current version', (tester) async {
      await pump(tester, Routes.terms);
      expect(find.text('Chumme Terms and Conditions'), findsOneWidget);
      expect(find.text('1. Agreement to these Terms'), findsOneWidget);

      final agree = find.widgetWithText(FilledButton, 'Agree');
      expect(find.text('Agree'), findsOneWidget);
      await tester.tap(find.text('Agree'));
      await tester.pump();
      expect(acceptances.saved, isEmpty, reason: 'box not ticked');
      expect(agree, findsNothing);

      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.tap(find.text('Agree'));
      await tester.pumpAndSettle();
      expect(acceptances.saved[LegalDoc.terms]?.version, '2026-10-14');
      expect(find.textContaining('You agreed on'), findsOneWidget);
    });

    testWidgets('an older agreement asks again; read-only has no footer', (tester) async {
      await pump(tester, Routes.withQuery(Routes.terms, {'readOnly': '1'}));
      expect(find.byType(Checkbox), findsNothing);

      await pump(tester, Routes.terms);
      acceptances.saved[LegalDoc.terms] = LegalAcceptance(
        version: '2026-01-01',
        acceptedAt: DateTime(2026),
      );
      await pump(tester, Routes.terms);
      expect(find.byType(Checkbox), findsOneWidget);
    });
  });

  group('privacy', () {
    testWidgets('picking an audience saves it', (tester) async {
      await pump(tester, Routes.privacySettings);
      expect(find.text('Followers only'), findsOneWidget);

      await tester.tap(find.text('Who can see my profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Private'));
      await tester.pumpAndSettle();

      expect(find.text('Private'), findsOneWidget);
      expect(store.saved['@chumme/privacy-settings']?['visibility'], 'Private');
    });

    testWidgets('a failed save says so and retries', (tester) async {
      await pump(tester, Routes.privacySettings);
      store.failWrites = true;
      await tester.tap(find.text('Show activity status'));
      await tester.pumpAndSettle();
      expect(find.text('Your latest changes weren’t saved.'), findsOneWidget);

      store.failWrites = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Your latest changes weren’t saved.'), findsNothing);
      expect(store.saved['@chumme/privacy-settings']?['activityStatus'], isFalse);
    });

    testWidgets('download my data shares the export once, with no tokens', (tester) async {
      await pump(tester, Routes.privacySettings);
      exporter.done = Completer();
      await tester.scrollUntilVisible(find.text('Download my data'), 200);
      await tester.tap(find.text('Download my data'));
      await tester.pump();
      await tester.tap(find.text('Download my data'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      exporter.done.complete();
      await tester.pumpAndSettle();
      expect(exporter.saves, hasLength(1), reason: 'the second tap is ignored');
      final (name, json) = exporter.saves.single;
      expect(name, matches(RegExp(r'^chumme-data-\d{4}-\d{2}-\d{2}\.json$')));
      final payload = jsonDecode(json) as Map<String, dynamic>;
      expect(payload['account']['email'], 'mina@x.y');
      expect(payload['privacySettings']['visibility'], 'Followers only');
      expect(payload['likedTracks'], [
        {'id': 's1', 'title': '500 Miles', 'durationSeconds': 182.0, 'releaseDate': null},
      ]);
      expect(json, isNot(contains('token')));
      expect(find.text('Export ready'), findsNothing, reason: 'the share sheet was the answer');
    });

    testWidgets('with no share sheet, it says where the file went', (tester) async {
      await pump(tester, Routes.privacySettings);
      exporter.shareable = false;
      await tester.scrollUntilVisible(find.text('Download my data'), 200);
      await tester.tap(find.text('Download my data'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Export ready'), findsOneWidget);
      expect(find.textContaining('Sharing isn’t available'), findsOneWidget);
    });

    testWidgets('delete account asks twice, then deletes and signs out', (tester) async {
      await pump(tester, Routes.privacySettings);
      await tester.scrollUntilVisible(find.text('Delete account'), 200);
      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();
      expect(find.text('Delete your account?'), findsOneWidget);
      await tester.tap(button('Continue'));
      await tester.pumpAndSettle();
      expect(find.textContaining('mina@x.y will lose access'), findsOneWidget);
      await tester.tap(button('Keep my account'));
      await tester.pumpAndSettle();
      expect(account.calls, isEmpty);

      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();
      await tester.tap(button('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(button('Delete permanently'));
      await tester.pumpAndSettle();
      expect(account.calls, ['delete']);
      expect(session.signedOut, isTrue);
    });
  });

  group('notifications', () {
    testWidgets('pausing everything, and expanding a category', (tester) async {
      await pump(tester, Routes.notificationSettings);
      expect(find.text('You’re receiving notifications'), findsOneWidget);
      expect(find.text('Transactional'), findsNothing, reason: 'shopping categories dropped');

      await tester.tap(find.text('All notifications'));
      await tester.pumpAndSettle();
      expect(find.text('All notifications are paused'), findsOneWidget);
      expect(store.saved['@chumme/notification-settings']?['master'], isFalse);

      await tester.tap(find.text('All notifications'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Account & security'), 200);
      await tester.tap(find.text('Account & security'));
      await tester.pumpAndSettle();
      expect(find.text('Required'), findsNWidgets(2), reason: 'push and email');
    });

    testWidgets('all channels off warns, and Turn on push fixes it', (tester) async {
      await pump(tester, Routes.notificationSettings);
      for (final label in ['Push notifications', 'Email', 'In-app']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      expect(find.text('No delivery channels are on'), findsOneWidget);
      await tester.tap(find.text('Turn on push'));
      await tester.pumpAndSettle();
      expect(find.text('You’re receiving notifications'), findsOneWidget);
    });

    testWidgets('push blocked by the system says so, and Allow asks', (tester) async {
      const blocked = 'Notifications are off for Chumme in your device settings.';
      await pump(tester, Routes.notificationSettings, notificationsAllowed: false);
      expect(find.text(blocked), findsOneWidget);

      await tester.tap(button('Allow'));
      await tester.pumpAndSettle();
      expect(notifications.allows, 1);
      expect(find.text(blocked), findsNothing);
    });

    testWidgets('no blocked notice while push is off', (tester) async {
      await pump(tester, Routes.notificationSettings, notificationsAllowed: false);
      await tester.tap(find.text('Push notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Notifications are off for Chumme in your device settings.'), findsNothing);
    });
  });

  group('security & login', () {
    testWidgets('username saves with the Save button', (tester) async {
      await pump(tester, Routes.securityLogin);
      expect(find.bySemanticsLabel('Save Username'), findsNothing, reason: 'unchanged');
      await tester.enterText(find.widgetWithText(TextField, 'Username'), 'mina2');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Save Username'));
      await tester.pumpAndSettle();
      expect(account.calls, ['username mina2']);
      expect(session.refreshes, 1);
      expect(find.text('Username changed'), findsOneWidget);
    });

    testWidgets('email change waits for the code; cancelling reverts', (tester) async {
      await pump(tester, Routes.securityLogin);
      final field = find.widgetWithText(TextField, 'Email');
      await tester.enterText(field, 'new@chumme.app');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Save Email'));
      await tester.pumpAndSettle();

      expect(account.calls, ['request-email new@chumme.app']);
      expect(find.text('Confirm your new email'), findsOneWidget);
      expect(find.textContaining('mina@x.y is still your sign-in address'), findsOneWidget);

      // Dismiss the sheet.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(account.calls.last, 'cancel-email');
      expect(tester.widget<TextField>(field).controller!.text, 'mina@x.y');
    });

    testWidgets('password change: wrong code shows inline, right code finishes', (tester) async {
      await pump(tester, Routes.securityLogin);
      Finder field(String hint) => find.widgetWithText(TextField, hint);
      await tester.enterText(field('Current password'), 'Oldpass1');
      await tester.enterText(field('New password'), 'Newpass12');
      await tester.enterText(field('Confirm new password'), 'Newpass12');
      await tester.pump();
      expect(find.text('Strong'), findsOneWidget);
      expect(find.text('Passwords match'), findsOneWidget);

      await tester.ensureVisible(find.text('Update password'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update password'));
      await tester.pumpAndSettle();
      expect(account.calls, ['request-password Oldpass1']);
      expect(find.text('Confirm your password change'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, '000000');
      await tester.pumpAndSettle();
      expect(find.text('That code is wrong'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, '123456');
      await tester.pumpAndSettle();
      expect(account.calls.last, 'confirm-password 123456 Newpass12');
      expect(find.textContaining('Password changed'), findsOneWidget);
    });

    testWidgets('a wrong current password shows on the form', (tester) async {
      await pump(tester, Routes.securityLogin);
      Finder field(String hint) => find.widgetWithText(TextField, hint);
      await tester.enterText(field('Current password'), 'wrong');
      await tester.enterText(field('New password'), 'Newpass12');
      await tester.enterText(field('Confirm new password'), 'Newpass12');
      await tester.pump();
      await tester.ensureVisible(find.text('Update password'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update password'));
      await tester.pumpAndSettle();
      expect(find.text('Your current password is incorrect'), findsOneWidget);
      expect(find.text('Confirm your password change'), findsNothing);
    });
  });
}
