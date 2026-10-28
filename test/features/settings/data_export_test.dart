import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/features/collab/data/music_models.dart';
import 'package:chumme/features/settings/data/data_export.dart';
import 'package:chumme/features/settings/data/notification_settings.dart';
import 'package:chumme/features/settings/data/privacy_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// What RN `buildPayload` in `exportData.ts` writes for the same inputs.
const rnFixture = {
  'export': {
    'generatedAt': '2026-10-28T01:02:03.000Z',
    'app': 'Chumme',
    'appVersion': '1.0.0 (1)',
    'scope': 'device',
    'note': 'Contains data stored on this device. Server-held content is not included.',
  },
  'account': {
    'id': 'me',
    'email': 'mina@x.y',
    'username': 'mina',
    'name': 'Mina Park',
    'mobileNumber': null,
    'emailVerified': true,
    'onboardingCompleted': true,
  },
  'privacySettings': {
    'visibility': 'Private',
    'message': 'Followers',
    'invite': 'Everyone',
    'comment': 'Everyone',
    'activityStatus': false,
  },
  'notificationSettings': {
    'master': true,
    'toggles': {'ch.push': true, 'ch.email': false},
    'frequency': 'digest',
    'digest': 'weekly',
    'quiet': true,
    'quietFrom': '22:00',
    'quietTo': '07:30',
  },
  'likedTracks': [
    {'id': 's1', 'title': '500 Miles', 'durationSeconds': 182.5, 'releaseDate': '2024-05-01'},
    {'id': 's2', 'title': 'Untimed', 'durationSeconds': null, 'releaseDate': null},
  ],
};

void main() {
  final now = DateTime.utc(2026, 10, 28, 1, 2, 3);

  test('the export matches RN key for key', () {
    final payload = buildDataExport(
      now: now,
      appVersion: '1.0.0 (1)',
      user: const AppUser(
        id: 'me',
        email: 'mina@x.y',
        username: 'mina',
        name: 'Mina Park',
        onboardingCompleted: true,
        emailVerified: true,
      ),
      privacy: const PrivacySettings(visibility: 'Private', activityStatus: false),
      notifications: const NotificationSettings(
        master: true,
        toggles: {'ch.push': true, 'ch.email': false},
        frequency: Frequency.digest,
        digest: DigestCadence.weekly,
        quietTo: TimeOfDay(hour: 7, minute: 30),
      ),
      liked: [
        Track.fromJson(const {
          'id': 's1',
          'title': '500 Miles',
          'duration': 182.5,
          'release_date': '2024-05-01',
        }),
        const Track(id: 's2', title: 'Untimed'),
      ],
    );
    expect(payload, rnFixture);
  });

  test('signed out, the account is null and nothing else is missing', () {
    final payload = buildDataExport(
      now: now,
      appVersion: '1.0.0',
      user: null,
      privacy: const PrivacySettings(),
      notifications: NotificationSettings.defaults(),
      liked: const [],
    );
    expect(payload.keys, rnFixture.keys);
    expect(payload['account'], isNull);
    expect(payload['likedTracks'], isEmpty);
  });

  test('the file is named after the UTC date, as RN', () {
    expect(exportFileName(DateTime.utc(2026, 10, 28, 23, 59)), 'chumme-data-2026-10-28.json');
  });

  test('a liked song keeps its release date through storage', () {
    final stored = Track.fromStoredJson(
      Track.fromJson(const {'id': 's1', 'title': 'A', 'release_date': '2024-05-01'}).toStoredJson(),
    );
    expect(stored.releaseDate, '2024-05-01');
  });
}
