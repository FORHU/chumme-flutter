import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/permissions/notification_permission.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/device_settings.dart';
import '../data/notification_settings.dart';
import '../widgets/settings_list.dart';

/// Notifications, from Settings. Port of RN `app/notifications.tsx`.
///
/// Preferences are saved on this device, as in RN: chumme-api has no
/// notification-preferences endpoint, and this app doesn't send push alerts
/// yet. A footnote says so, rather than implying the switches act today.
///
/// Changes from RN: the shopping categories are gone (see
/// `notification_settings.dart`), quiet hours use the system time picker,
/// every switch row toggles from anywhere on the row, and push says so when
/// the system blocks Chumme's notifications.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final _expanded = <String>{};

  NotificationSettingsController get _notifier => ref.read(notificationSettingsProvider.notifier);

  void _edit(NotificationSettings Function(NotificationSettings) edit) => _notifier.change(edit);

  Future<void> _pickTime({required bool from, required TimeOfDay current}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: current,
      helpText: from ? 'Quiet hours start' : 'Quiet hours end',
    );
    if (picked == null) return;
    _edit((s) => from ? s.copyWith(quietFrom: picked) : s.copyWith(quietTo: picked));
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(notificationSettingsProvider);
    final saved = settings.value;

    final Widget body;
    if (saved == null && settings.hasError) {
      // Editing defaults here would overwrite what the user saved (RN).
      body = ChummeStateView(
        icon: PhosphorIconsRegular.warningCircle,
        title: 'Couldn’t load your notification settings',
        subtitle: 'Check your device storage and try again.',
        onRetry: () => ref.invalidate(notificationSettingsProvider),
      );
    } else if (saved == null) {
      body = const SettingsListSkeleton(label: 'Loading notification settings');
    } else {
      body = _form(context, saved);
    }

    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('Notifications')),
      body: body,
    );
  }

  Widget _form(BuildContext context, Saved<NotificationSettings> saved) {
    final s = saved.value;
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final email = ref.watch(currentUserProvider)?.email ?? '';
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final noChannels = s.noChannels;
    // Unknown while checking: say nothing rather than flash a warning.
    final blocked = ref.watch(notificationsAllowedProvider).value == false;

    return ListView(
      padding: EdgeInsets.only(
        top: ChummeSpace.s2,
        bottom: MediaQuery.paddingOf(context).bottom + ChummeSpace.s8,
      ),
      children: [
        if (saved.saveFailed) SaveFailedBanner(onRetry: _notifier.retrySave),
        // Master switch.
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3),
            child: InkWell(
              borderRadius: BorderRadius.circular(ChummeRadius.md),
              onTap: () => _edit((s) => s.copyWith(master: !s.master)),
              child: Padding(
                padding: const EdgeInsets.all(ChummeSpace.s3),
                child: Row(
                  spacing: 14,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: chumme.fills.brandBtn,
                        borderRadius: BorderRadius.circular(ChummeRadius.sm),
                      ),
                      child: Icon(PhosphorIconsFill.bell, size: 18, color: c.textOnBrand),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(
                            'All notifications',
                            style: t.titleMedium?.copyWith(color: c.textPrimary),
                          ),
                          Text(
                            !s.master
                                ? 'All notifications are paused'
                                : noChannels
                                ? 'No delivery channels are on'
                                : 'You’re receiving notifications',
                            style: t.bodySmall?.copyWith(color: c.textMuted),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: s.master,
                      onChanged: (on) => _edit((s) => s.copyWith(master: on)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Everything below dims and stops responding while paused.
        IgnorePointer(
          ignoring: !s.master,
          child: ExcludeSemantics(
            excluding: !s.master,
            child: AnimatedOpacity(
              opacity: s.master ? 1 : 0.4,
              duration: reduceMotion ? Duration.zero : ChummeMotion.state,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SettingsSeparator(),
                  const SettingsSectionHeader('Delivery channels'),
                  for (final channel in DeliveryChannel.values)
                    SettingsSwitchRow(
                      icon: channel.icon,
                      label: channel.label,
                      subtitle:
                          channel.description ??
                          (email.isNotEmpty ? 'Sent to $email' : 'Sent to your email'),
                      value: s.isOn(channelKey(channel.name)),
                      onChanged: (_) => _edit((s) => s.toggle(channelKey(channel.name))),
                    ),
                  if (noChannels)
                    _ChannelNotice(
                      message: 'All delivery channels are off, so you won’t get any notifications.',
                      action: 'Turn on push',
                      onAction: () => _edit((s) => s.toggle(channelKey('push'))),
                    )
                  else if (blocked && s.isOn(channelKey('push')))
                    _ChannelNotice(
                      message: 'Notifications are off for Chumme in your device settings.',
                      action: 'Allow',
                      onAction: () async {
                        await ref.read(notificationPermissionProvider).allow();
                        ref.invalidate(notificationsAllowedProvider);
                      },
                    ),
                  const SettingsSeparator(),
                  const SettingsSectionHeader('Categories'),
                  for (final category in notificationCategories)
                    _CategoryBlock(
                      category: category,
                      settings: s,
                      expanded: _expanded.contains(category.id),
                      onToggleExpanded: () => setState(() {
                        if (!_expanded.remove(category.id)) _expanded.add(category.id);
                      }),
                      onToggle: (key) => _edit((s) => s.toggle(key)),
                    ),
                  const SettingsSeparator(),
                  const SettingsSectionHeader('Frequency & timing'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: ChummeSpace.s2,
                      children: [
                        Text('Delivery style', style: t.titleSmall),
                        SegmentedButton<Frequency>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: Frequency.instant, label: Text('Instant')),
                            ButtonSegment(value: Frequency.digest, label: Text('Digest')),
                          ],
                          selected: {s.frequency},
                          onSelectionChanged: (v) => _edit((s) => s.copyWith(frequency: v.first)),
                        ),
                        Text(
                          describeFrequency(s.frequency, s.digest),
                          style: t.bodySmall?.copyWith(color: c.textMuted),
                        ),
                        if (s.frequency == Frequency.digest)
                          Row(
                            children: [
                              Expanded(child: Text('Summary frequency', style: t.bodyMedium)),
                              SegmentedButton<DigestCadence>(
                                showSelectedIcon: false,
                                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                                segments: const [
                                  ButtonSegment(value: DigestCadence.daily, label: Text('Daily')),
                                  ButtonSegment(value: DigestCadence.weekly, label: Text('Weekly')),
                                ],
                                selected: {s.digest},
                                onSelectionChanged: (v) =>
                                    _edit((s) => s.copyWith(digest: v.first)),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: ChummeSpace.s2),
                  SettingsSwitchRow(
                    icon: PhosphorIconsRegular.moon,
                    label: 'Quiet hours',
                    subtitle: 'Pause alerts during these hours',
                    value: s.quiet,
                    onChanged: (on) => _edit((s) => s.copyWith(quiet: on)),
                  ),
                  if (s.quiet)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(52, 0, ChummeSpace.s6, ChummeSpace.s2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: ChummeSpace.s2,
                        children: [
                          Row(
                            spacing: ChummeSpace.s3,
                            children: [
                              Expanded(
                                child: _TimeButton(
                                  label: 'From',
                                  time: s.quietFrom,
                                  onTap: () => _pickTime(from: true, current: s.quietFrom),
                                ),
                              ),
                              Expanded(
                                child: _TimeButton(
                                  label: 'To',
                                  time: s.quietTo,
                                  onTap: () => _pickTime(from: false, current: s.quietTo),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            spacing: 6,
                            children: [
                              Icon(PhosphorIconsRegular.globe, size: 14, color: c.pink300),
                              // Zone names can be long ("Pacific Standard Time").
                              Expanded(
                                child: Text(
                                  'Times use your device time zone '
                                  '(${DateTime.now().timeZoneName})',
                                  style: t.bodySmall?.copyWith(
                                    fontSize: ChummeType.bodySm,
                                    color: c.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  const SettingsSeparator(),
                  const SettingsSectionHeader('Sound & badges'),
                  for (final row in extraRows)
                    SettingsSwitchRow(
                      icon: row.icon,
                      label: row.label,
                      subtitle: row.description,
                      value: s.isOn(extraKey(row.id)),
                      onChanged: (_) => _edit((s) => s.toggle(extraKey(row.id))),
                    ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(ChummeSpace.s6, ChummeSpace.s5, ChummeSpace.s6, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: ChummeSpace.s2,
            children: [
              Icon(PhosphorIconsRegular.info, size: 16, color: c.textMuted),
              Expanded(
                child: Text(
                  'Changes save automatically on this device. Chumme doesn’t send push or '
                  'email alerts from this app yet; these choices will apply when it does.',
                  style: t.bodySmall?.copyWith(fontSize: ChummeType.bodySm, color: c.textMuted),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Why notifications won't arrive, under the delivery channels: every
/// channel is off, or the system blocks push.
class _ChannelNotice extends StatelessWidget {
  const _ChannelNotice({required this.message, required this.action, required this.onAction});

  final String message;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.fromLTRB(ChummeSpace.s5, ChummeSpace.s1, ChummeSpace.s5, 0),
        padding: const EdgeInsets.fromLTRB(
          ChummeSpace.s3,
          ChummeSpace.s2,
          ChummeSpace.s2,
          ChummeSpace.s2,
        ),
        decoration: BoxDecoration(
          color: c.glassSurface,
          borderRadius: BorderRadius.circular(ChummeRadius.sm),
          border: Border.all(color: c.borderBrand),
        ),
        child: Row(
          spacing: ChummeSpace.s2,
          children: [
            Icon(PhosphorIconsRegular.bellSlash, size: 18, color: c.pink300),
            Expanded(child: Text(message, style: t.bodySmall)),
            TextButton(onPressed: onAction, child: Text(action)),
          ],
        ),
      ),
    );
  }
}

/// One category: a summary row that expands to its channels and types.
class _CategoryBlock extends StatelessWidget {
  const _CategoryBlock({
    required this.category,
    required this.settings,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onToggle,
  });

  final NotificationCategory category;
  final NotificationSettings settings;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion ? Duration.zero : ChummeMotion.state;

    Widget subLabel(String text) => Padding(
      padding: const EdgeInsets.only(top: ChummeSpace.s3, bottom: ChummeSpace.s1),
      child: Text(text, style: t.labelSmall?.copyWith(color: c.textMuted, letterSpacing: 1)),
    );

    Widget subSwitch(String label, String key) => MergeSemantics(
      child: InkWell(
        onTap: () => onToggle(key),
        child: Row(
          children: [
            Expanded(child: Text(label, style: t.bodyMedium)),
            Switch(value: settings.isOn(key), onChanged: (_) => onToggle(key)),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: expanded,
          child: SettingsRow(
            icon: category.icon,
            label: category.name,
            subtitle: category.description,
            onTap: onToggleExpanded,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: ChummeSpace.s2,
              children: [
                Text(
                  settings.summarize(category),
                  style: t.bodyMedium?.copyWith(color: c.pink300, fontWeight: FontWeight.w600),
                ),
                AnimatedRotation(
                  turns: expanded ? 0.25 : 0,
                  duration: duration,
                  child: Icon(PhosphorIconsBold.caretRight, size: 16, color: c.textMuted),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: duration,
          curve: ChummeMotion.stateCurve,
          alignment: Alignment.topCenter,
          child: !expanded
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(64, 0, ChummeSpace.s5, ChummeSpace.s3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      subLabel('CHANNELS'),
                      for (final channel in Channel.values)
                        if (category.lockedChannels.contains(channel))
                          _RequiredRow(label: channelLabel(channel))
                        else
                          subSwitch(
                            channelLabel(channel),
                            categoryChannelKey(category.id, channel),
                          ),
                      subLabel('NOTIFY ME ABOUT'),
                      for (final type in category.types)
                        subSwitch(type.label, categoryTypeKey(category.id, type.id)),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// A channel the category always uses, e.g. security alerts by email.
class _RequiredRow extends StatelessWidget {
  const _RequiredRow({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      label: '$label, required',
      excludeSemantics: true,
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            Expanded(child: Text(label, style: t.bodyMedium)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: ShapeDecoration(shape: const StadiumBorder(), color: c.surfaceCardHover),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Icon(PhosphorIconsFill.lock, size: 11, color: c.textMuted),
                  Text('Required', style: t.labelSmall?.copyWith(color: c.textMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the system time picker. RN `TimeField`.
class _TimeButton extends StatelessWidget {
  const _TimeButton({required this.label, required this.time, required this.onTap});

  final String label;
  final TimeOfDay time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final formatted = MaterialLocalizations.of(context)
        .formatTimeOfDay(time, alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context));
    return Semantics(
      button: true,
      label: 'Quiet hours ${label.toLowerCase()}, $formatted',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ChummeRadius.sm),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3, vertical: 10),
          decoration: BoxDecoration(
            color: c.glassSurface,
            borderRadius: BorderRadius.circular(ChummeRadius.sm),
            border: Border.all(color: c.borderStrong),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: t.labelSmall?.copyWith(color: c.textMuted)),
              Text(formatted, style: t.titleMedium?.copyWith(color: c.textPrimary)),
            ],
          ),
        ),
      ),
    );
  }
}
