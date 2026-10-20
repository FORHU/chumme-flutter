import 'dart:async';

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
import '../../collab/data/music_models.dart';
import '../../collab/providers/library_providers.dart';
import '../../collab/providers/liked_songs.dart';
import '../../collab/widgets/artwork.dart';
import '../../collab/widgets/playlist_sheets.dart';
import '../../moderation/providers/blocked_users_provider.dart';
import '../providers/user_level_provider.dart';
import '../widgets/edit_profile_sheet.dart';
import '../widgets/level_card.dart';

/// The Profile tab. Port of RN `app/(tabs)/profile.tsx`, limited to what the
/// Flutter app can back with real screens so far.
///
/// Not ported yet: the first-visit coach marks, and the library search that
/// filtered the rows and playlists.
///
/// Changes from RN:
/// - Liked Songs and playlists open in this tab's stack, so the back button
///   comes back here. RN rendered Liked Songs in place but sent playlists over
///   to the Collab tab.
/// - "New playlist" makes one right here. RN's + jumped to the Collab
///   library's Playlists tab.
/// - Edit profile has a button as well as the tap on your photo, which was
///   RN's only way in and gave no sign it could be tapped.
/// - The level card's numbers are still RN's fixed placeholder tally (no
///   endpoint counts takes, chants or events yet), so the card says so.
/// - Blocked accounts sits here, one tap away, with its count. RN buries it
///   under Settings › Privacy.
/// - "View public profile" shows your page the way others see it.
/// - Rows sit in one quiet group per section (outline icons, counts on the
///   right) instead of a glowing card and icon tile each, so the eye goes to
///   your stuff rather than the chrome. Pink is kept for New playlist.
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

  /// Your account, plus the liked songs and playlists listed under it.
  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(playlistsProvider);
    await Future.wait([
      ref.read(authSessionProvider.notifier).refreshUser(),
      ref.read(likedSongsProvider.notifier).refresh().catchError((Object _) {}),
      ref.read(playlistsProvider.future).then<void>((_) {}, onError: (_) {}),
    ]);
  }

  Future<void> _newPlaylist(BuildContext context) async {
    final created = await showCreatePlaylistSheet(context);
    if (created != null && context.mounted) {
      unawaited(context.push(Routes.profilePlaylistLocation(created.id)));
    }
  }

  Future<void> _editProfile(BuildContext context) async {
    final saved = await showEditProfileSheet(context);
    if ((saved ?? false) && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final blocked = ref.watch(blockedUsersProvider).value;
    final likedCount = ref.watch(likedSongsProvider).length;
    final playlists = ref.watch(playlistsProvider);
    final error = Theme.of(context).colorScheme.error;
    final brand = context.chumme.colors.brandPrimary;

    // Signing out swaps the route a frame later; draw nothing meanwhile.
    if (user == null) return const Scaffold();

    // Only a count worth seeing; an empty list says nothing.
    final blockedCount = switch (blocked?.length) {
      null || 0 => null,
      final n => '$n',
    };

    return Scaffold(
      body: ChummeAmbientBackground(
        child: RefreshIndicator(
          onRefresh: () => _refresh(ref),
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
                _IdentityHeader(user: user, onEdit: () => _editProfile(context)),
                const SizedBox(height: ChummeSpace.s5),
                LevelCard(level: ref.watch(userLevelProvider)),
                const SizedBox(height: ChummeSpace.s4),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: ChummeSpace.s2,
                  runSpacing: ChummeSpace.s2,
                  children: [
                    ChummeButton(
                      label: 'Edit profile',
                      variant: ChummeButtonVariant.secondary,
                      size: ChummeButtonSize.sm,
                      onPressed: () => _editProfile(context),
                    ),
                    ChummeButton(
                      label: 'View public profile',
                      variant: ChummeButtonVariant.secondary,
                      size: ChummeButtonSize.sm,
                      onPressed: () =>
                          context.push(Routes.userLocation(user.id, username: user.username)),
                    ),
                  ],
                ),
                const _SectionLabel('Your stuff'),
                ChummeListGroup(
                  children: [
                    ChummeListRow(
                      icon: PhosphorIconsRegular.heart,
                      title: 'Liked Songs',
                      value: likedCount > 0 ? '$likedCount' : null,
                      onPressed: () => context.push(Routes.profileLiked),
                    ),
                    ChummeListRow(
                      icon: PhosphorIconsRegular.microphone,
                      title: 'My Recordings',
                      onPressed: () => context.push(Routes.myRecordings),
                    ),
                    ChummeListRow(
                      icon: PhosphorIconsRegular.usersThree,
                      title: 'Collabs',
                      onPressed: () => context.go(Routes.collab),
                    ),
                    ChummeListRow(
                      icon: PhosphorIconsRegular.globe,
                      title: 'My Circles',
                      onPressed: () => context.go(Routes.community),
                    ),
                  ],
                ),
                const _SectionLabel('Playlists'),
                ChummeListGroup(
                  children: [
                    ..._playlistRows(context, ref, playlists),
                    ChummeListRow(
                      icon: PhosphorIconsRegular.plus,
                      title: 'New playlist',
                      accent: brand,
                      onPressed: () => _newPlaylist(context),
                    ),
                  ],
                ),
                const _SectionLabel('Account'),
                ChummeListGroup(
                  children: [
                    ChummeListRow(
                      icon: PhosphorIconsRegular.gear,
                      title: 'Settings',
                      onPressed: () => context.push(Routes.settings),
                    ),
                    ChummeListRow(
                      icon: PhosphorIconsRegular.prohibit,
                      title: 'Blocked accounts',
                      value: blockedCount,
                      onPressed: () => context.push(Routes.blockedAccounts),
                    ),
                  ],
                ),
                if (kDebugMode) ...[
                  const _SectionLabel('Developer'),
                  ChummeListGroup(
                    children: [
                      ChummeListRow(
                        icon: PhosphorIconsRegular.wrench,
                        title: 'API check',
                        onPressed: () => context.push(Routes.apiCheck),
                      ),
                      ChummeListRow(
                        icon: PhosphorIconsRegular.palette,
                        title: 'Design system',
                        onPressed: () => context.push(Routes.designSystem),
                      ),
                    ],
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

/// A row per playlist with its cover and song count. Nothing while they first
/// load; a failed load says so and retries on tap. A refresh keeps the old
/// rows up until the new ones arrive.
List<Widget> _playlistRows(
  BuildContext context,
  WidgetRef ref,
  AsyncValue<List<Playlist>> playlists,
) => [
  if (playlists.value case final items?)
    for (final p in items)
      ChummeListRow(
        leading: Artwork(imageUrl: p.artworkUrl, size: 36, radius: 6, fallbackKey: p.id),
        title: p.name,
        value: '${p.trackCount}',
        onPressed: () => context.push(Routes.profilePlaylistLocation(p.id)),
      )
  else if (playlists.hasError)
    ChummeListRow(
      icon: PhosphorIconsRegular.warningCircle,
      title: 'Couldn’t load your playlists',
      value: 'Retry',
      accent: Theme.of(context).colorScheme.error,
      onPressed: () => ref.invalidate(playlistsProvider),
    ),
];

/// Photo, name and handle, centred. RN `ProfileIdentityHeader` without the
/// level card. Tapping the photo edits the profile, as in RN.
class _IdentityHeader extends StatelessWidget {
  const _IdentityHeader({required this.user, required this.onEdit});

  final AppUser user;
  final VoidCallback onEdit;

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
        GestureDetector(
          onTap: onEdit,
          // The Edit profile button says the same to a screen reader.
          excludeFromSemantics: true,
          child: ChummeAvatar(
            src: user.avatarUrl,
            name: 'Your profile photo',
            initials: ChummeAvatar.initialsOf(name.isEmpty ? '?' : name),
            size: 110,
            ring: true,
          ),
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
