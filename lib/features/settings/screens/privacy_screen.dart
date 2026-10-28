import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/dialogs.dart';
import '../../../ds/sheets.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../moderation/providers/blocked_users_provider.dart';
import '../data/account_repository.dart';
import '../data/data_export.dart';
import '../data/device_settings.dart';
import '../data/privacy_settings.dart';
import '../widgets/settings_list.dart';

/// Privacy, from Settings. Port of RN `app/privacy.tsx`.
///
/// The audience choices and activity status are saved on this device, as in
/// RN; chumme-api doesn't enforce them yet. The screen says so in a footnote,
/// as the Privacy Policy does.
///
/// Left out from RN: Discovery preferences (that screen isn't in this app)
/// and the two switches noted on [PrivacySettings], so Data & personalization
/// holds only Download my data.
class PrivacyScreen extends ConsumerStatefulWidget {
  const PrivacyScreen({super.key});

  @override
  ConsumerState<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends ConsumerState<PrivacyScreen> {
  bool _deleting = false;
  bool _exporting = false;

  /// RN `handleExport`. A second tap while one runs is ignored.
  Future<void> _export(BuildContext row) async {
    if (_exporting) return;
    final box = row.findRenderObject()! as RenderBox;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      final result = await ref
          .read(dataExportProvider)
          .run(origin: box.localToGlobal(Offset.zero) & box.size);
      if (!result.shared) {
        messenger.toast(
          'Saved as ${result.fileName}. Sharing isn’t available on this device.',
          title: 'Export ready',
        );
      }
    } on Object catch (e) {
      Log.warn('[Privacy] Export failed: $e');
      messenger.toast(
        'Could not build your data export. Please try again.',
        title: 'Export failed',
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _pickAudience(Audience audience, String current) async {
    final picked = await showChummeSheet<String>(
      context,
      builder: (_) => _AudienceSheet(sheet: audienceSheets[audience]!, selected: current),
    );
    if (picked == null || picked == current) return;
    ref.read(privacySettingsProvider.notifier).change((s) => s.withAudience(audience, picked));
  }

  /// Irreversible, so it takes two deliberate confirmations (RN).
  Future<void> _deleteAccount() async {
    final email = ref.read(currentUserProvider)?.email ?? '';
    final first = await showChummeConfirm(
      context,
      title: 'Delete your account?',
      message:
          'This permanently removes your Chumme profile, recordings and collaborations. '
          'It cannot be undone.',
      confirmLabel: 'Continue',
      destructive: true,
    );
    if (!first || !mounted) return;
    final second = await showChummeConfirm(
      context,
      title: 'This cannot be undone',
      message: email.isNotEmpty
          ? '$email will lose access to Chumme immediately and permanently. Are you certain?'
          : 'You will lose access to Chumme immediately and permanently. Are you certain?',
      confirmLabel: 'Delete permanently',
      cancelLabel: 'Keep my account',
      destructive: true,
    );
    if (!second || !mounted) return;

    setState(() => _deleting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(accountRepositoryProvider).deleteAccount();
    } on ApiException catch (e) {
      messenger.toast(
        'Could not delete account. ${errorMessage(e)} '
        'If it was deleted, you have been signed out.',
      );
    } finally {
      // Sign out either way: the delete isn't atomic with its response, so a
      // timeout can leave the account gone with the session still open (RN).
      await ref.read(authSessionProvider.notifier).signOut();
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(privacySettingsProvider);
    final saved = settings.value;

    final Widget body;
    if (saved == null && settings.hasError) {
      body = ChummeStateView(
        icon: PhosphorIconsRegular.warningCircle,
        title: 'Couldn’t load your privacy settings',
        subtitle: 'Your saved choices are kept. Try again.',
        onRetry: () => ref.invalidate(privacySettingsProvider),
      );
    } else if (saved == null) {
      body = const SettingsListSkeleton(label: 'Loading privacy settings');
    } else {
      body = _form(context, saved);
    }

    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('Privacy')),
      body: body,
    );
  }

  Widget _form(BuildContext context, Saved<PrivacySettings> saved) {
    final s = saved.value;
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final blocked = ref.watch(blockedUsersProvider).value?.length;
    final notifier = ref.read(privacySettingsProvider.notifier);

    SettingsRow audienceRow(Audience a, IconData icon, {String? subtitle}) => SettingsRow(
      icon: icon,
      label: audienceSheets[a]!.title,
      subtitle: subtitle,
      value: s.audience(a),
      onTap: () => _pickAudience(a, s.audience(a)),
    );

    return ListView(
      padding: EdgeInsets.only(
        top: ChummeSpace.s2,
        bottom: MediaQuery.paddingOf(context).bottom + ChummeSpace.s8,
      ),
      children: [
        if (saved.saveFailed) SaveFailedBanner(onRetry: notifier.retrySave),
        const SettingsSectionHeader('Profile visibility'),
        audienceRow(
          Audience.visibility,
          PhosphorIconsRegular.eye,
          subtitle: 'Controls who can view your profile',
        ),
        SettingsSwitchRow(
          icon: PhosphorIconsRegular.broadcast,
          label: 'Show activity status',
          subtitle: 'Show when you’re online or listening',
          value: s.activityStatus,
          onChanged: (on) => notifier.change((s) => s.withActivityStatus(on)),
        ),
        const SettingsSeparator(),
        const SettingsSectionHeader('Interactions'),
        audienceRow(Audience.message, PhosphorIconsRegular.chatCircleDots),
        audienceRow(Audience.invite, PhosphorIconsRegular.usersThree),
        audienceRow(Audience.comment, PhosphorIconsRegular.chatCenteredText),
        const SettingsSeparator(),
        const SettingsSectionHeader('Blocking'),
        SettingsRow(
          icon: PhosphorIconsRegular.prohibit,
          label: 'Blocked accounts',
          value: blocked == null ? null : (blocked == 0 ? 'None' : '$blocked'),
          valueMuted: true,
          onTap: () => context.push(Routes.blockedAccounts),
        ),
        const SettingsSeparator(),
        const SettingsSectionHeader('Data & personalization'),
        Builder(
          builder: (row) => SettingsRow(
            icon: PhosphorIconsRegular.downloadSimple,
            label: 'Download my data',
            subtitle: 'Export what Chumme stores on this device',
            onTap: _exporting ? null : () => _export(row),
            trailing: _exporting
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
          ),
        ),
        const SettingsSeparator(),
        const SettingsSectionHeader('Danger zone'),
        SettingsRow(
          icon: PhosphorIconsRegular.warning,
          label: 'Delete account',
          subtitle: 'Permanently remove your account and data',
          destructive: true,
          onTap: _deleting ? null : _deleteAccount,
          trailing: _deleting
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : null,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(ChummeSpace.s6, ChummeSpace.s5, ChummeSpace.s6, 0),
          child: Text(
            'Visibility and interaction choices are saved on this device.',
            style: t.bodySmall?.copyWith(fontSize: ChummeType.bodySm, color: c.textMuted),
          ),
        ),
      ],
    );
  }
}

/// RN `OptionSheet`: the audience choices as a radio list.
class _AudienceSheet extends StatelessWidget {
  const _AudienceSheet({required this.sheet, required this.selected});

  final AudienceSheet sheet;
  final String selected;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s3, 0, ChummeSpace.s3, ChummeSpace.s4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Semantics(
                  header: true,
                  child: Text(sheet.title, style: t.titleMedium?.copyWith(color: c.textPrimary)),
                ),
                Text(sheet.subtitle, style: t.bodySmall?.copyWith(color: c.textMuted)),
              ],
            ),
          ),
          const SizedBox(height: ChummeSpace.s3),
          RadioGroup<String>(
            groupValue: selected,
            onChanged: (v) => Navigator.pop(context, v),
            child: Column(
              children: [
                for (final option in sheet.options)
                  RadioListTile<String>(
                    value: option.value,
                    title: Text(option.value, style: t.bodyLarge),
                    subtitle: Text(
                      option.description,
                      style: t.bodySmall?.copyWith(color: c.textMuted),
                    ),
                    controlAffinity: ListTileControlAffinity.trailing,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(ChummeRadius.md),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
