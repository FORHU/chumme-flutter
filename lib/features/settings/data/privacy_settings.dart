import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'device_settings.dart';

/// The privacy screen's choices. RN `modules/settings/privacy/model.ts`.
///
/// Audiences are stored as their display strings, as RN does; [audienceSheets]
/// is the one place that defines the vocabulary.
///
/// Left out from RN: "Appear in discovery" and "Ad personalization". Discovery
/// isn't part of this app, and Chumme shows no ads (see the Privacy Policy),
/// so both switches would change nothing.
class PrivacySettings {
  const PrivacySettings({
    this.visibility = 'Followers only',
    this.message = 'Followers',
    this.invite = 'Everyone',
    this.comment = 'Everyone',
    this.activityStatus = true,
  });

  factory PrivacySettings.fromJson(Map<String, dynamic>? json) {
    const d = PrivacySettings();
    if (json == null) return d;
    String pick(Audience a, String fallback) {
      final v = json[a.name];
      return v is String && audienceSheets[a]!.options.any((o) => o.value == v) ? v : fallback;
    }

    return PrivacySettings(
      visibility: pick(Audience.visibility, d.visibility),
      message: pick(Audience.message, d.message),
      invite: pick(Audience.invite, d.invite),
      comment: pick(Audience.comment, d.comment),
      activityStatus: json['activityStatus'] as bool? ?? d.activityStatus,
    );
  }

  final String visibility;
  final String message;
  final String invite;
  final String comment;
  final bool activityStatus;

  String audience(Audience a) => switch (a) {
    Audience.visibility => visibility,
    Audience.message => message,
    Audience.invite => invite,
    Audience.comment => comment,
  };

  PrivacySettings withAudience(Audience a, String value) => PrivacySettings(
    visibility: a == Audience.visibility ? value : visibility,
    message: a == Audience.message ? value : message,
    invite: a == Audience.invite ? value : invite,
    comment: a == Audience.comment ? value : comment,
    activityStatus: activityStatus,
  );

  PrivacySettings withActivityStatus(bool on) => PrivacySettings(
    visibility: visibility,
    message: message,
    invite: invite,
    comment: comment,
    activityStatus: on,
  );

  Map<String, dynamic> toJson() => {
    'visibility': visibility,
    'message': message,
    'invite': invite,
    'comment': comment,
    'activityStatus': activityStatus,
  };
}

enum Audience { visibility, message, invite, comment }

typedef AudienceOption = ({String value, String description});

class AudienceSheet {
  const AudienceSheet({required this.title, required this.subtitle, required this.options});

  final String title;
  final String subtitle;
  final List<AudienceOption> options;
}

/// RN `AUDIENCE_SHEETS`.
const audienceSheets = {
  Audience.visibility: AudienceSheet(
    title: 'Who can see my profile',
    subtitle: 'Choose who can view your Chumme profile',
    options: [
      (value: 'Everyone', description: 'Anyone on Chumme'),
      (value: 'Followers only', description: 'Only people who follow you'),
      (value: 'Private', description: 'Only you'),
    ],
  ),
  Audience.message: AudienceSheet(
    title: 'Who can message me',
    subtitle: 'Choose who can start a conversation',
    options: [
      (value: 'Everyone', description: 'Anyone can message you'),
      (value: 'Followers', description: 'Only people you follow back'),
      (value: 'No one', description: 'Turn off direct messages'),
    ],
  ),
  Audience.invite: AudienceSheet(
    title: 'Who can invite me to rooms',
    subtitle: 'Room & collaboration invites',
    options: [
      (value: 'Everyone', description: 'Anyone can invite you'),
      (value: 'Followers', description: 'Only people you follow back'),
      (value: 'No one', description: 'No room invites'),
    ],
  ),
  Audience.comment: AudienceSheet(
    title: 'Who can comment on my posts',
    subtitle: 'Comments on your tracks & posts',
    options: [
      (value: 'Everyone', description: 'Anyone can comment'),
      (value: 'Followers', description: 'Only your followers'),
      (value: 'No one', description: 'Turn off comments'),
    ],
  ),
};

final privacySettingsProvider =
    AsyncNotifierProvider<PrivacySettingsController, Saved<PrivacySettings>>(
      PrivacySettingsController.new,
    );

class PrivacySettingsController extends DeviceSettingsController<PrivacySettings> {
  @override
  String get storageKey => '@chumme/privacy-settings';

  @override
  PrivacySettings fromJson(Map<String, dynamic>? json) => PrivacySettings.fromJson(json);

  @override
  Map<String, dynamic> toJson(PrivacySettings value) => value.toJson();
}
