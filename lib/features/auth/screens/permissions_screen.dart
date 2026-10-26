import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/logging/logger.dart';
import '../../../core/permissions/notification_permission.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';

/// The last onboarding step: ask for the microphone. Port of RN
/// `app/(auth)/permissions.tsx`. On Android it asks to show notifications
/// too (see [NotificationPermission]).
///
/// Both buttons finish onboarding first (RN `finalizeOnboarding`), so a
/// declined permission or a network hiccup can't trap the user here. Once the
/// session says onboarded, the router moves on to Circles by itself.
class PermissionsScreen extends ConsumerStatefulWidget {
  const PermissionsScreen({super.key});

  @override
  ConsumerState<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends ConsumerState<PermissionsScreen> {
  bool _busy = false;

  Future<void> _allow() async {
    if (_busy) return;
    setState(() => _busy = true);
    // Ask first: finishing onboarding navigates away, which would leave the
    // system dialog over the next screen.
    try {
      await Permission.microphone.request();
    } catch (e, st) {
      Log.error('[permissions] mic request failed', e, st);
    }
    await ref.read(notificationPermissionProvider).requestOnce();
    await ref.read(authSessionProvider.notifier).finalizeOnboarding();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _later() async {
    if (_busy) return;
    // Otherwise the tabs would ask as soon as they open.
    await ref.read(notificationPermissionProvider).markRequested();
    await ref.read(authSessionProvider.notifier).finalizeOnboarding();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.chumme.colors;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: ChummeAmbientBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(ChummeSpace.s6),
            child: Column(
              children: [
                const Spacer(),
                const _MicIllustration(),
                const SizedBox(height: ChummeSpace.s8),
                Text(
                  'Chumme needs your mic',
                  style: text.headlineMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: ChummeSpace.s3),
                Text(
                  'To sing, collaborate, and record with others, we need access to your microphone.'
                  '${Platform.isAndroid ? ' We’ll also ask to send you notifications.' : ''}',
                  style: text.bodyLarge?.copyWith(color: colors.textSecondary),
                  textAlign: TextAlign.center,
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  child: ChummeButton(
                    label: _busy ? 'Setting up...' : 'Allow access',
                    size: ChummeButtonSize.lg,
                    loading: _busy,
                    onPressed: _allow,
                  ),
                ),
                const SizedBox(height: ChummeSpace.s3),
                TextButton(
                  onPressed: _busy ? null : _later,
                  child: Text(
                    'Maybe later',
                    style: text.titleSmall?.copyWith(color: colors.textSecondary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Three soft rings around a brand mic that bobs up and down (RN `FloatingIcon`).
class _MicIllustration extends StatefulWidget {
  const _MicIllustration();

  @override
  State<_MicIllustration> createState() => _MicIllustrationState();
}

class _MicIllustrationState extends State<_MicIllustration> with SingleTickerProviderStateMixin {
  late final _float = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final still = MediaQuery.disableAnimationsOf(context);
    Widget ring(double size, double alpha, Widget child) => Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: ChummePalette.white.withValues(alpha: alpha),
      ),
      child: child,
    );
    final mic = ring(
      128,
      0.05,
      ring(
        96,
        0.08,
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: chumme.gradients.brandIcon),
          child: const Icon(PhosphorIconsFill.microphone, color: ChummePalette.white, size: 32),
        ),
      ),
    );
    if (still) return mic;
    return AnimatedBuilder(
      animation: _float,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, -10 * Curves.easeInOutSine.transform(_float.value)),
        child: child,
      ),
      child: mic,
    );
  }
}
