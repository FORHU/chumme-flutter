import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../collab/widgets/karaoke/karaoke_tour.dart';
import '../data/app_version.dart';
import '../widgets/settings_list.dart';

/// Settings, from the Profile tab. Port of RN `app/settings.tsx`.
///
/// Left out from RN, because each did nothing there: Help Center (no
/// destination) and Rate Chumme (no store link). App Tutorial replays the
/// karaoke tour in the next room ([replayKaraokeTours]).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _replayTutorial(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await replayKaraokeTours();
      messenger.toast('The tour will show the next time you join a karaoke room.');
    } on Object catch (e) {
      Log.warn('[Settings] Could not reset the tour: $e');
      messenger.toast('Could not reset the tour. Please try again.');
    }
  }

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
          const SettingsSeparator(),
          SettingsRow(
            icon: PhosphorIconsRegular.compass,
            label: 'App Tutorial',
            subtitle: 'Show the karaoke tour again',
            onTap: () => _replayTutorial(context),
          ),
          if (version != null)
            Padding(
              padding: const EdgeInsets.only(top: ChummeSpace.s6),
              child: Text(
                'Version $version',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: context.chumme.colors.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}
