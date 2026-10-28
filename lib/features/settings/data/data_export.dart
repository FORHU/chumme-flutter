import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/auth/app_user.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/logging/logger.dart';
import '../../collab/data/music_models.dart';
import '../../collab/providers/liked_songs.dart';
import 'app_version.dart';
import 'notification_settings.dart';
import 'privacy_settings.dart';

/// "Download my data": what Chumme keeps on this device, as a JSON file
/// handed to the share sheet. Port of RN `modules/settings/privacy/exportData.ts`.
///
/// Device-side only, as in RN: chumme-api has no export endpoint, so posts,
/// recordings and room history aren't in it, and the file says so in
/// `export.scope`. Credentials never are: every field is picked by name.
///
/// Differences from RN: `privacySettings` has no `appearInDiscovery`,
/// `adPersonalization` or `blocked` (this app leaves those out, see
/// [PrivacySettings]), and `appVersion` carries the build number.
typedef ExportResult = ({String fileName, bool shared, String path});

/// RN `chumme-data-YYYY-MM-DD.json`, from the UTC date as RN's `toISOString`.
String exportFileName(DateTime now) =>
    'chumme-data-${now.toUtc().toIso8601String().substring(0, 10)}.json';

/// RN `buildPayload`, key for key.
Map<String, dynamic> buildDataExport({
  required DateTime now,
  required String appVersion,
  required AppUser? user,
  required PrivacySettings privacy,
  required NotificationSettings notifications,
  required List<Track> liked,
}) => {
  'export': {
    'generatedAt': now.toUtc().toIso8601String(),
    'app': 'Chumme',
    'appVersion': appVersion,
    'scope': 'device',
    'note': 'Contains data stored on this device. Server-held content is not included.',
  },
  'account': user == null
      ? null
      : {
          'id': user.id,
          'email': user.email,
          'username': user.username,
          'name': user.name,
          'mobileNumber': user.mobileNumber,
          'emailVerified': user.emailVerified,
          'onboardingCompleted': user.onboardingCompleted,
        },
  'privacySettings': privacy.toJson(),
  'notificationSettings': notifications.toJson(),
  'likedTracks': [
    for (final t in liked)
      {
        'id': t.id,
        'title': t.title,
        'durationSeconds': t.durationSeconds,
        'releaseDate': t.releaseDate,
      },
  ],
};

/// Writes the file and opens the share sheet. Swapped in tests.
class DataExporter {
  const DataExporter();

  /// [origin] is where the sheet pops over on iPad. `shared` is false when
  /// the device has no share sheet; the file is still written.
  Future<ExportResult> save(String fileName, String json, {Rect? origin}) async {
    // The temp folder, as RN's cache: the OS may reclaim it once shared.
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(json, flush: true);
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          title: 'Export Chumme data',
          sharePositionOrigin: origin,
        ),
      );
      return (fileName: fileName, shared: true, path: file.path);
    } on Object catch (e) {
      // Dismissing the sheet doesn't throw, so this is a device that can't share.
      Log.warn('[DataExport] Share sheet failed: $e');
      return (fileName: fileName, shared: false, path: file.path);
    }
  }
}

final dataExporterProvider = Provider((ref) => const DataExporter());

final dataExportProvider = Provider(DataExport.new);

class DataExport {
  const DataExport(this._ref);

  final Ref _ref;

  /// RN `exportMyData`. Throws when the settings can't be read or the file
  /// can't be written.
  Future<ExportResult> run({Rect? origin}) async {
    final now = DateTime.now();
    final payload = buildDataExport(
      now: now,
      appVersion: await _ref.read(appVersionProvider.future),
      user: _ref.read(currentUserProvider),
      privacy: (await _ref.read(privacySettingsProvider.future)).value,
      notifications: (await _ref.read(notificationSettingsProvider.future)).value,
      liked: _ref.read(likedSongsProvider),
    );
    return _ref
        .read(dataExporterProvider)
        .save(
          exportFileName(now),
          const JsonEncoder.withIndent('  ').convert(payload),
          origin: origin,
        );
  }
}
