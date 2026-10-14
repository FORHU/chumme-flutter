import 'package:flutter/material.dart' show IconData, TimeOfDay;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'device_settings.dart';

/// The notifications screen's choices. RN `modules/settings/notifications/model.ts`.
///
/// Every switch is one boolean in a flat [NotificationSettings.toggles] map
/// keyed by dotted path (`ch.push`, `cat.social.email`, `cat.social.t.likes`),
/// so a new category ships without a migration: anything a saved blob
/// predates falls back to its default.
///
/// Left out from RN: the "Transactional" (orders, receipts) and "Reminders"
/// (abandoned cart, renewals) categories. They came from a generic design
/// template; Chumme sells nothing.

enum Channel { push, email, sms }

enum DeliveryChannel {
  push('Push notifications', 'Alerts on this device', PhosphorIconsRegular.deviceMobile),
  email('Email', null, PhosphorIconsRegular.envelope),
  sms('SMS', 'Text messages to your phone', PhosphorIconsRegular.chatText),
  inapp('In-app', 'Shown inside Chumme', PhosphorIconsRegular.appWindow);

  const DeliveryChannel(this.label, this.description, this.icon);

  final String label;

  /// Null: "Sent to" the user's email.
  final String? description;
  final IconData icon;
}

String channelLabel(Channel c) => switch (c) {
  Channel.push => 'Push',
  Channel.email => 'Email',
  Channel.sms => 'SMS',
};

String channelKey(String channel) => 'ch.$channel';
String categoryChannelKey(String category, Channel channel) => 'cat.$category.${channel.name}';
String categoryTypeKey(String category, String type) => 'cat.$category.t.$type';
String extraKey(String id) => 'more.$id';

class NotificationCategory {
  const NotificationCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.defaults,
    required this.types,
    this.locked = false,
    this.lockedChannels = const {},
  });

  final String id;
  final String name;
  final String description;
  final IconData icon;

  /// A padlock beside the name: the category itself can't be silenced.
  final bool locked;

  /// Shown as "Required" instead of a switch.
  final Set<Channel> lockedChannels;
  final Map<Channel, bool> defaults;
  final List<({String id, String label, bool on})> types;
}

const notificationCategories = [
  NotificationCategory(
    id: 'security',
    name: 'Account & security',
    description: 'Logins, password changes, alerts',
    icon: PhosphorIconsRegular.shieldCheck,
    locked: true,
    lockedChannels: {Channel.push, Channel.email},
    defaults: {Channel.push: true, Channel.email: true, Channel.sms: true},
    types: [
      (id: 'login', label: 'New login alerts', on: true),
      (id: 'pwd', label: 'Password changes', on: true),
      (id: 'suspicious', label: 'Suspicious activity', on: true),
    ],
  ),
  NotificationCategory(
    id: 'social',
    name: 'Activity & social',
    description: 'Comments, mentions, likes, follows',
    icon: PhosphorIconsRegular.heart,
    defaults: {Channel.push: true, Channel.email: false, Channel.sms: false},
    types: [
      (id: 'followers', label: 'New followers', on: true),
      (id: 'comments', label: 'Comments on my posts', on: true),
      (id: 'mentions', label: 'Mentions', on: true),
      (id: 'likes', label: 'Likes', on: false),
    ],
  ),
  NotificationCategory(
    id: 'product',
    name: 'System & product updates',
    description: 'New features, maintenance windows',
    icon: PhosphorIconsRegular.sparkle,
    defaults: {Channel.push: true, Channel.email: false, Channel.sms: false},
    types: [
      (id: 'features', label: 'New features', on: true),
      (id: 'maintenance', label: 'Maintenance windows', on: true),
    ],
  ),
  NotificationCategory(
    id: 'marketing',
    name: 'Marketing & promotions',
    description: 'Offers, newsletters, product picks',
    icon: PhosphorIconsRegular.megaphone,
    defaults: {Channel.push: false, Channel.email: false, Channel.sms: false},
    types: [
      (id: 'offers', label: 'Special offers', on: false),
      (id: 'newsletter', label: 'Newsletter', on: false),
      (id: 'recs', label: 'Recommended for you', on: false),
    ],
  ),
];

const extraRows = [
  (
    id: 'badge',
    label: 'Badge count',
    description: 'Show unread count on the app icon',
    icon: PhosphorIconsRegular.circle,
  ),
  (
    id: 'sound',
    label: 'Sound',
    description: 'Play a sound for new alerts',
    icon: PhosphorIconsRegular.speakerHigh,
  ),
  (
    id: 'vibrate',
    label: 'Vibration',
    description: 'Vibrate for new alerts',
    icon: PhosphorIconsRegular.vibrate,
  ),
];

enum Frequency { instant, digest }

enum DigestCadence { daily, weekly }

class NotificationSettings {
  const NotificationSettings({
    required this.master,
    required this.toggles,
    this.frequency = Frequency.instant,
    this.digest = DigestCadence.daily,
    this.quiet = true,
    this.quietFrom = const TimeOfDay(hour: 22, minute: 0),
    this.quietTo = const TimeOfDay(hour: 7, minute: 0),
  });

  factory NotificationSettings.defaults() =>
      NotificationSettings(master: true, toggles: defaultToggles());

  /// Saved values win; anything added since the blob was written falls back
  /// to its default.
  factory NotificationSettings.fromJson(Map<String, dynamic>? json) {
    final d = NotificationSettings.defaults();
    if (json == null) return d;
    final saved = json['toggles'];
    final toggles = {
      ...d.toggles,
      if (saved is Map)
        for (final e in saved.entries)
          if (e.key is String && e.value is bool) e.key as String: e.value as bool,
    };
    // A required channel has no switch, so a stored `false` can only be stale.
    // Re-assert it rather than silence security alerts nobody could turn off.
    for (final category in notificationCategories) {
      for (final channel in category.lockedChannels) {
        toggles[categoryChannelKey(category.id, channel)] = true;
      }
    }
    return NotificationSettings(
      master: json['master'] as bool? ?? d.master,
      toggles: toggles,
      frequency: Frequency.values.asNameMap()[json['frequency']] ?? d.frequency,
      digest: DigestCadence.values.asNameMap()[json['digest']] ?? d.digest,
      quiet: json['quiet'] as bool? ?? d.quiet,
      quietFrom: _time(json['quietFrom']) ?? d.quietFrom,
      quietTo: _time(json['quietTo']) ?? d.quietTo,
    );
  }

  final bool master;
  final Map<String, bool> toggles;
  final Frequency frequency;
  final DigestCadence digest;
  final bool quiet;
  final TimeOfDay quietFrom;
  final TimeOfDay quietTo;

  bool isOn(String key) => toggles[key] ?? false;

  /// Every delivery channel off: the master switch says on, but nothing can
  /// reach the user.
  bool get noChannels => DeliveryChannel.values.every((c) => !isOn(channelKey(c.name)));

  NotificationSettings copyWith({
    bool? master,
    Map<String, bool>? toggles,
    Frequency? frequency,
    DigestCadence? digest,
    bool? quiet,
    TimeOfDay? quietFrom,
    TimeOfDay? quietTo,
  }) => NotificationSettings(
    master: master ?? this.master,
    toggles: toggles ?? this.toggles,
    frequency: frequency ?? this.frequency,
    digest: digest ?? this.digest,
    quiet: quiet ?? this.quiet,
    quietFrom: quietFrom ?? this.quietFrom,
    quietTo: quietTo ?? this.quietTo,
  );

  NotificationSettings toggle(String key) => copyWith(toggles: {...toggles, key: !isOn(key)});

  Map<String, dynamic> toJson() => {
    'master': master,
    'toggles': toggles,
    'frequency': frequency.name,
    'digest': digest.name,
    'quiet': quiet,
    'quietFrom': _hhmm(quietFrom),
    'quietTo': _hhmm(quietTo),
  };

  /// "Push · Email", or "Off".
  String summarize(NotificationCategory category) {
    final on = Channel.values.where((ch) => isOn(categoryChannelKey(category.id, ch)));
    return on.isEmpty ? 'Off' : on.map(channelLabel).join(' · ');
  }

  static String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  /// "HH:MM" (RN's format), or null.
  static TimeOfDay? _time(Object? raw) {
    final m = raw is String ? RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(raw.trim()) : null;
    if (m == null) return null;
    final h = int.parse(m[1]!), min = int.parse(m[2]!);
    return h > 23 || min > 59 ? null : TimeOfDay(hour: h, minute: min);
  }
}

Map<String, bool> defaultToggles() => {
  channelKey('push'): true,
  channelKey('email'): true,
  channelKey('sms'): false,
  channelKey('inapp'): true,
  extraKey('badge'): true,
  extraKey('sound'): true,
  extraKey('vibrate'): true,
  for (final category in notificationCategories) ...{
    for (final channel in Channel.values)
      categoryChannelKey(category.id, channel): category.defaults[channel] ?? false,
    for (final type in category.types) categoryTypeKey(category.id, type.id): type.on,
  },
};

String describeFrequency(Frequency f, DigestCadence d) => f == Frequency.instant
    ? 'Get notified the moment things happen.'
    : 'Bundle alerts into a ${d.name} summary.';

/// Quiet hours usually wrap midnight (22:00 → 07:00). Equal ends are an empty
/// window; [to] is exclusive. RN `isWithinQuietHours`.
bool isWithinQuietHours(TimeOfDay from, TimeOfDay to, DateTime now) {
  final start = from.hour * 60 + from.minute;
  final end = to.hour * 60 + to.minute;
  if (start == end) return false;
  final current = now.hour * 60 + now.minute;
  return start < end ? current >= start && current < end : current >= start || current < end;
}

final notificationSettingsProvider =
    AsyncNotifierProvider<NotificationSettingsController, Saved<NotificationSettings>>(
      NotificationSettingsController.new,
    );

class NotificationSettingsController extends DeviceSettingsController<NotificationSettings> {
  @override
  String get storageKey => '@chumme/notification-settings';

  @override
  NotificationSettings fromJson(Map<String, dynamic>? json) => NotificationSettings.fromJson(json);

  @override
  Map<String, dynamic> toJson(NotificationSettings value) => value.toJson();
}
