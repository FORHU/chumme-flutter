import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/app_version.dart';
import '../widgets/settings_list.dart';

/// Settings, from the Profile tab. Port of RN `app/settings.tsx`.
///
/// Left out from RN, because each did nothing there: Help Center (no
/// destination), Rate Chumme (no store link), and App Tutorial (the tour
/// isn't ported).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(appVersionProvider).value;
    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('Settings')),
      body: ListView(
        padding: EdgeInsets.only(
          top: ChummeSpace.s2,
          bottom: MediaQuery.paddingOf(context).bottom + ChummeSpace.s8,
        ),
        children: [
          const SettingsSectionHeader('Account'),
          SettingsRow(
            icon: PhosphorIconsRegular.key,
            label: 'Security & Login',
            onTap: () => context.push(Routes.securityLogin),
          ),
          SettingsRow(
            icon: PhosphorIconsRegular.bell,
            label: 'Notifications',
            onTap: () => context.push(Routes.notificationSettings),
          ),
          SettingsRow(
            icon: PhosphorIconsRegular.lock,
            label: 'Privacy',
            onTap: () => context.push(Routes.privacySettings),
          ),
          const SettingsSeparator(),
          const SettingsSectionHeader('Legal'),
          SettingsRow(
            icon: PhosphorIconsRegular.fileText,
            label: 'Terms of Service',
            onTap: () => context.push(Routes.terms),
          ),
          SettingsRow(
            icon: PhosphorIconsRegular.shieldCheck,
            label: 'Privacy Policy',
            onTap: () => context.push(Routes.privacyPolicy),
          ),
          if (version != null)
            Padding(
              padding: const EdgeInsets.only(top: ChummeSpace.s6),
              child: Text(
                'Version $version',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: context.chumme.colors.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}
