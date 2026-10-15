import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/auth/app_user.dart';
import '../../../core/auth/auth_session.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../moderation/providers/blocked_users_provider.dart';
import '../providers/user_level_provider.dart';
import '../widgets/level_card.dart';

/// The Profile tab. Port of RN `app/(tabs)/profile.tsx`, limited to what the
/// Flutter app can back with real screens so far.
///
/// Not ported yet, each waiting on its feature: My Recordings, Liked Songs,
/// Collabs and Playlists (Collab), Edit Profile, and the first-visit
/// coach marks. The library search goes with them; it only filtered those
/// rows.
///
/// Changes from RN:
/// - The level card's numbers are still RN's fixed placeholder tally (no
///   endpoint counts takes, chants or events yet), so the card says so.
/// - Blocked accounts sits here, one tap away, with its count. RN buries it
///   under Settings › Privacy.
/// - "View public profile" shows your page the way others see it.
/// - Log out asks first. RN signs out on a single tap of a row at the bottom
///   of a scrolling list.
/// - Pull to refresh re-reads your account.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You’ll need to log in again to chat in your Circles.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    // The router takes it from here once the session is gone.
    if (ok ?? false) await ref.read(authSessionProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final blocked = ref.watch(blockedUsersProvider).value;
    final error = Theme.of(context).colorScheme.error;

    // Signing out swaps the route a frame later; draw nothing meanwhile.
    if (user == null) return const Scaffold();

    final blockedCount = switch (blocked?.length) {
      null => null,
      0 => 'None',
      1 => '1 account',
      final n => '$n accounts',
    };

    return Scaffold(
      body: ChummeAmbientBackground(
        child: RefreshIndicator(
          onRefresh: () => ref.read(authSessionProvider.notifier).refreshUser(),
          child: BackdropGroup(
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                ChummeSpace.s4,
                MediaQuery.paddingOf(context).top + ChummeSpace.s6,
                ChummeSpace.s4,
                ChummeSpace.s7,
              ),
              children: [
                _IdentityHeader(user: user),
                const SizedBox(height: ChummeSpace.s5),
                LevelCard(level: ref.watch(userLevelProvider)),
                const SizedBox(height: ChummeSpace.s4),
                Center(
                  child: ChummeButton(
                    label: 'View public profile',
                    variant: ChummeButtonVariant.secondary,
                    size: ChummeButtonSize.sm,
                    onPressed: () =>
                        context.push(Routes.userLocation(user.id, username: user.username)),
                  ),
                ),
                const _SectionLabel('Your stuff'),
                ChummeListCard(
                  icon: const ChummeIconTile(icon: Icon(PhosphorIconsFill.globe), size: 40),
                  title: 'My Circles',
                  subtitle: 'Your communities and chat rooms',
                  onPressed: () => context.go(Routes.community),
                ),
                const _SectionLabel('Privacy & safety'),
                ChummeListCard(
                  icon: const ChummeIconTile(icon: Icon(PhosphorIconsFill.prohibit), size: 40),
                  title: 'Blocked accounts',
                  subtitle: blockedCount ?? 'People you’ve blocked',
                  onPressed: () => context.push(Routes.blockedAccounts),
                ),
                const _SectionLabel('Account'),
                ChummeListCard(
                  icon: const ChummeIconTile(icon: Icon(PhosphorIconsFill.gear), size: 40),
                  title: 'Settings',
                  subtitle: 'Security, notifications, privacy and legal',
                  onPressed: () => context.push(Routes.settings),
                ),
                if (kDebugMode) ...[
                  const _SectionLabel('Developer'),
                  ChummeListCard(
                    icon: const ChummeIconTile(icon: Icon(PhosphorIconsFill.wrench), size: 40),
                    title: 'API check',
                    subtitle: 'Debug builds only',
                    onPressed: () => context.push(Routes.apiCheck),
                  ),
                  const SizedBox(height: ChummeSpace.s3),
                  ChummeListCard(
                    icon: const ChummeIconTile(icon: Icon(PhosphorIconsFill.palette), size: 40),
                    title: 'Design system',
                    subtitle: 'Debug builds only',
                    onPressed: () => context.push(Routes.designSystem),
                  ),
                ],
                const SizedBox(height: ChummeSpace.s7),
                Center(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: error,
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s5),
                    ),
                    onPressed: () => _confirmLogout(context, ref),
                    icon: const Icon(PhosphorIconsRegular.signOut, size: 20),
                    label: const Text('Log out'),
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

/// Photo, name and handle, centred. RN `ProfileIdentityHeader` without the
/// level card.
class _IdentityHeader extends StatelessWidget {
  const _IdentityHeader({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final name = user.displayName;
    // Accounts with no display name fall back to the username, which would
    // otherwise print twice.
    final showHandle = user.username.isNotEmpty && user.username != name;

    return Column(
      children: [
        ChummeAvatar(
          src: user.avatarUrl,
          name: 'Your profile photo',
          initials: ChummeAvatar.initialsOf(name.isEmpty ? '?' : name),
          size: 110,
          ring: true,
        ),
        const SizedBox(height: 14),
        Semantics(
          header: true,
          child: Text(
            name.isEmpty ? 'Your profile' : name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: t.headlineSmall?.copyWith(color: c.textPrimary),
          ),
        ),
        if (showHandle)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '@${user.username}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.bodyMedium?.copyWith(color: c.textMuted),
            ),
          ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ChummeSpace.s2,
        ChummeSpace.s7,
        ChummeSpace.s2,
        ChummeSpace.s3,
      ),
      child: Semantics(
        header: true,
        child: Text(
          text.toUpperCase(),
          style: t.labelSmall?.copyWith(color: c.textMuted, letterSpacing: 1),
        ),
      ),
    );
  }
}
