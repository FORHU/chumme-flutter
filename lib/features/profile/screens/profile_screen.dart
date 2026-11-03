import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../app/theme_mode_provider.dart';
import '../../../core/auth/app_user.dart';
import '../../../core/auth/auth_session.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/sheets.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../../ds/dialogs.dart';
import '../../collab/providers/library_providers.dart';
import '../../collab/providers/liked_songs.dart';
import '../../collab/widgets/playlist_sheets.dart';
import '../../collab/widgets/playlist_shelf.dart';
import '../../moderation/providers/blocked_users_provider.dart';
import '../providers/user_level_provider.dart';
import '../widgets/edit_profile_sheet.dart';
import '../widgets/level_card.dart';
import '../widgets/profile_header.dart';
import '../data/device_cover.dart';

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
/// - Edit profile is in the menu and on the cover's camera as well as the
///   tap on your photo, which was RN's only way in and gave no sign it could
///   be tapped.
/// - Account things (edit, public page, Settings, Blocked accounts, Log out)
///   sit in the menu (☰) on the cover, so the page itself is just you and
///   your stuff.
/// - The level card's numbers are still RN's fixed placeholder tally (no
///   endpoint counts takes, chants or events yet), so the card says so.
/// - Blocked accounts is in the menu, with its count. RN buries it under
///   Settings › Privacy.
/// - "View public profile" shows your page the way others see it.
/// - A cover photo heads the page, with your photo on the sheet's edge below
///   it; RN has no cover. Without one, a dark brand gradient stands in. It's
///   kept on this phone until the API can store it (`DeviceCovers`).
/// - Rows sit in one quiet group per section (outline icons, counts on the
///   right) instead of a glowing card and icon tile each, so the eye goes to
///   your stuff rather than the chrome. Pink is kept for New playlist.
/// - Playlists are a sideways shelf of covers rather than RN's list.
/// - Log out asks first. RN signs out on a single tap of a row at the bottom
///   of a scrolling list.
/// - Pull to refresh re-reads your account.
/// - A sun/moon button on the cover switches between light and dark mode
///   (kept on this phone). RN is dark-only.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showChummeConfirm(
      context,
      title: 'Log out?',
      message: 'You’ll need to log in again to chat in your Circles.',
      confirmLabel: 'Log out',
      destructive: true,
    );
    // The router takes it from here once the session is gone.
    if (ok) await ref.read(authSessionProvider.notifier).signOut();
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
      showChummeToast(context, 'Profile updated');
    }
  }

  /// Everything about the account rather than its content. Each row closes
  /// the menu first, so one that opens a sheet or dialog doesn't stack on it.
  void _openMenu(BuildContext context, WidgetRef ref, AppUser user) {
    void then(BuildContext sheet, VoidCallback action) {
      Navigator.of(sheet).pop();
      action();
    }

    showChummeSheet<void>(
      context,
      builder: (sheet) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: ChummeSpace.s2),
        child: Consumer(
          // Not `ref`: actions must use the page's, which outlives the
          // menu they close.
          builder: (sheet, sheetRef, _) {
            final blocked = sheetRef.watch(blockedUsersProvider).value?.length ?? 0;
            final divider = Divider(height: 1, color: sheet.chumme.colors.borderSubtle);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ProfileMenuHeading(user: user),
                divider,
                ChummeListRow(
                  icon: PhosphorIconsRegular.pencilSimple,
                  title: 'Edit profile',
                  onPressed: () => then(sheet, () => _editProfile(context)),
                ),
                ChummeListRow(
                  icon: PhosphorIconsRegular.userCircle,
                  title: 'View public profile',
                  onPressed: () => then(
                    sheet,
                    () => context.push(Routes.userLocation(user.id, username: user.username)),
                  ),
                ),
                divider,
                ChummeListRow(
                  icon: PhosphorIconsRegular.gear,
                  title: 'Settings',
                  onPressed: () => then(sheet, () => context.push(Routes.settings)),
                ),
                ChummeListRow(
                  icon: PhosphorIconsRegular.prohibit,
                  title: 'Blocked accounts',
                  // Only a count worth seeing; none says nothing.
                  value: blocked > 0 ? '$blocked' : null,
                  onPressed: () => then(sheet, () => context.push(Routes.blockedAccounts)),
                ),
                if (kDebugMode) ...[
                  divider,
                  ChummeListRow(
                    icon: PhosphorIconsRegular.wrench,
                    title: 'API check',
                    onPressed: () => then(sheet, () => context.push(Routes.apiCheck)),
                  ),
                  ChummeListRow(
                    icon: PhosphorIconsRegular.palette,
                    title: 'Design system',
                    onPressed: () => then(sheet, () => context.push(Routes.designSystem)),
                  ),
                  ChummeListRow(
                    icon: PhosphorIconsRegular.textAa,
                    title: 'Large text',
                    onPressed: () => then(sheet, () => context.push(Routes.largeText)),
                  ),
                ],
                divider,
                ChummeListRow(
                  icon: PhosphorIconsRegular.signOut,
                  title: 'Log out',
                  accent: Theme.of(sheet).colorScheme.error,
                  onPressed: () => then(sheet, () => _confirmLogout(context, ref)),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final likedCount = ref.watch(likedSongsProvider).length;

    // Signing out swaps the route a frame later; draw nothing meanwhile.
    if (user == null) return const Scaffold();

    return Scaffold(
      // The cover photo sits under the status bar, with a dark scrim over its
      // top, so the icons stay light in either mode.
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        child: RefreshIndicator(
          // Below the status bar, over the cover.
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: () => _refresh(ref),
          child: BackdropGroup(
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: ChummeSpace.s7),
              children: [
                ProfileHeader(
                  user: user,
                  deviceCover: ref.watch(myDeviceCoverProvider).value,
                  light: Theme.brightnessOf(context) == Brightness.light,
                  onEdit: () => _editProfile(context),
                  onMenu: () => _openMenu(context, ref, user),
                  onToggleTheme: () => ref.read(themeModeProvider.notifier).toggle(),
                ),
                // One list item each, so the list stays lazy; the side gutter
                // goes on each instead of on the list, as the header and the
                // playlist shelf run edge to edge.
                for (final item in <Widget>[
                  const SizedBox(height: ChummeSpace.s6),
                  LevelCard(level: ref.watch(userLevelProvider)),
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
                  PlaylistShelf(
                    onNew: () => _newPlaylist(context),
                    onOpen: (p) => context.push(Routes.profilePlaylistLocation(p.id)),
                  ),
                ])
                  if (item is PlaylistShelf)
                    item
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
                      child: item,
                    ),
              ],
            ),
          ),
        ),
      ),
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
