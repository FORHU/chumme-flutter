import 'dart:async';
import 'dart:io';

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
import '../../collab/providers/library_providers.dart';
import '../../collab/providers/liked_songs.dart';
import '../../collab/widgets/artwork.dart';
import '../../collab/widgets/library_widgets.dart';
import '../../collab/widgets/playlist_sheets.dart';
import '../../moderation/providers/blocked_users_provider.dart';
import '../providers/user_level_provider.dart';
import '../widgets/edit_profile_sheet.dart';
import '../widgets/level_card.dart';
import '../widgets/profile_cover.dart';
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

  /// Everything about the account rather than its content. Each row closes
  /// the menu first, so one that opens a sheet or dialog doesn't stack on it.
  void _openMenu(BuildContext context, WidgetRef ref, AppUser user) {
    void then(BuildContext sheet, VoidCallback action) {
      Navigator.of(sheet).pop();
      action();
    }

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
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
                  _MenuHeading(user: user),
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
      body: RefreshIndicator(
        // Below the status bar, over the cover.
        edgeOffset: MediaQuery.paddingOf(context).top,
        onRefresh: () => _refresh(ref),
        child: BackdropGroup(
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: ChummeSpace.s7),
            children: [
              _ProfileHeader(
                user: user,
                deviceCover: ref.watch(myDeviceCoverProvider).value,
                onEdit: () => _editProfile(context),
                onMenu: () => _openMenu(context, ref, user),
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
                _PlaylistShelf(onNew: () => _newPlaylist(context)),
              ])
                if (item is _PlaylistShelf)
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
    );
  }
}

/// Your playlists as a sideways shelf of covers, New playlist first so it's
/// always in reach. Cards are sized so the last one on screen shows 30%,
/// which says there's more to swipe to.
///
/// Before the playlists first load only New playlist shows, which already
/// sets the shelf's height; a failed load adds a card that retries on tap. A
/// refresh keeps the old cards up until the new ones arrive.
class _PlaylistShelf extends ConsumerWidget {
  const _PlaylistShelf({required this.onNew});

  final VoidCallback onNew;

  static const _gap = ChummeSpace.s3;
  static const _gutter = ChummeSpace.s4;

  /// How much of the card at the screen edge shows.
  static const _peek = 0.3;

  /// Roughly how wide a card wants to be; wider screens fit more of them.
  static const _idealWidth = 150.0;

  /// Width for a card so [_peek] of one is left at the trailing edge, with
  /// at least two whole cards before it.
  static double cardWidth(double viewport) {
    final room = viewport - _gutter;
    final whole = ((room - _peek * _idealWidth) / (_idealWidth + _gap)).floor().clamp(2, 8);
    return (room - whole * _gap) / (whole + _peek);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(playlistsProvider);
    final c = context.chumme.colors;
    final error = Theme.of(context).colorScheme.error;

    return LayoutBuilder(
      builder: (context, box) {
        final width = cardWidth(box.maxWidth);

        /// A square face for the action cards: an icon on a faint outline.
        Widget actionFace(IconData icon, Color color) => SizedBox.square(
          dimension: width,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(ChummeRadius.sm),
              border: Border.all(color: c.borderStrong),
            ),
            child: Center(child: Icon(icon, size: 32, color: color)),
          ),
        );

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: _gutter),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _gap,
            children: [
              ShelfCard(
                width: width,
                title: 'New playlist',
                subtitle: ' ',
                semanticLabel: 'New playlist',
                onPressed: onNew,
                cover: actionFace(PhosphorIconsRegular.plus, c.brandPrimary),
              ),
              if (playlists.value case final items?)
                for (final p in items)
                  ShelfCard(
                    width: width,
                    title: p.name,
                    subtitle: p.trackCount == 1 ? '1 song' : '${p.trackCount} songs',
                    semanticLabel: '${p.name}, ${p.trackCount} songs',
                    onPressed: () => context.push(Routes.profilePlaylistLocation(p.id)),
                    cover: Artwork(
                      imageUrl: p.artworkUrl,
                      size: width,
                      radius: ChummeRadius.sm,
                      fallbackKey: p.id,
                    ),
                  )
              else if (playlists.hasError)
                ShelfCard(
                  width: width,
                  title: 'Couldn’t load',
                  subtitle: 'Tap to retry',
                  semanticLabel: 'Couldn’t load your playlists. Retry',
                  onPressed: () => ref.invalidate(playlistsProvider),
                  cover: actionFace(PhosphorIconsRegular.arrowClockwise, error),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Cover photo across the top, the page's sheet curving up over its lower
/// edge, and your photo sitting on the seam, with your name and handle under
/// it. The camera on the cover and a tap on the photo both edit the profile,
/// where the cover is changed; the menu beside the camera holds the rest.
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.user,
    required this.deviceCover,
    required this.onEdit,
    required this.onMenu,
  });

  final AppUser user;

  /// The cover kept on this phone, while the server can't store one.
  final File? deviceCover;
  final VoidCallback onEdit;
  final VoidCallback onMenu;

  static const _sheetRadius = 28.0;
  static const _photoSize = 104.0;

  /// The gap between the photo and the cover, in the sheet's colour.
  static const _photoRim = 4.0;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final top = MediaQuery.paddingOf(context).top;
    final ground = Theme.of(context).scaffoldBackgroundColor;
    final name = user.displayName;
    // Accounts with no display name fall back to the username, which would
    // otherwise print twice.
    final showHandle = user.username.isNotEmpty && user.username != name;

    // The sheet's top edge, which the photo is centred on.
    final seam = top + 150;
    const photoOuter = _photoSize + 2 * _photoRim;

    return Column(
      children: [
        SizedBox(
          height: seam + photoOuter / 2,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: seam + _sheetRadius,
                child: ExcludeSemantics(
                  child: ProfileCover(url: user.coverUrl, file: deviceCover),
                ),
              ),
              // Keeps the status bar and the camera button readable on a
              // bright photo.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: top + 72,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x66000000), Color(0x00000000)],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: seam,
                bottom: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: ground,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(_sheetRadius)),
                  ),
                ),
              ),
              PositionedDirectional(
                top: top + ChummeSpace.s2,
                end: ChummeSpace.s3,
                child: Row(
                  spacing: ChummeSpace.s2,
                  children: [
                    ChummeIconButton(
                      icon: const Icon(PhosphorIconsRegular.camera),
                      semanticLabel: 'Change cover photo',
                      size: 40,
                      onPressed: onEdit,
                    ),
                    ChummeIconButton(
                      icon: const Icon(PhosphorIconsRegular.list),
                      semanticLabel: 'Profile menu',
                      size: 40,
                      onPressed: onMenu,
                    ),
                  ],
                ),
              ),
              Positioned(
                top: seam - photoOuter / 2,
                left: 0,
                right: 0,
                child: Center(
                  child: GestureDetector(
                    onTap: onEdit,
                    // The Edit profile button says the same to a screen reader.
                    excludeFromSemantics: true,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: ground, shape: BoxShape.circle),
                      child: Padding(
                        padding: const EdgeInsets.all(_photoRim),
                        child: ChummeAvatar(
                          src: user.avatarUrl,
                          name: 'Your profile photo',
                          initials: ChummeAvatar.initialsOf(name.isEmpty ? '?' : name),
                          size: _photoSize,
                          ring: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: ChummeSpace.s3),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
          child: Semantics(
            header: true,
            child: Text(
              name.isEmpty ? 'Your profile' : name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: t.headlineSmall?.copyWith(color: c.textPrimary),
            ),
          ),
        ),
        if (showHandle)
          Padding(
            padding: const EdgeInsets.fromLTRB(ChummeSpace.s4, 2, ChummeSpace.s4, 0),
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

/// Who the menu is for: your photo, name and handle.
class _MenuHeading extends StatelessWidget {
  const _MenuHeading({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final name = user.displayName;
    return Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s4, 0, ChummeSpace.s4, ChummeSpace.s3),
      child: Row(
        spacing: ChummeSpace.s3,
        children: [
          ChummeAvatar(
            src: user.avatarUrl,
            initials: ChummeAvatar.initialsOf(name.isEmpty ? '?' : name),
            size: ChummeAvatarSize.md,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Your profile' : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleSmall?.copyWith(color: c.textPrimary),
                ),
                if (user.username.isNotEmpty)
                  Text(
                    '@${user.username}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySmall?.copyWith(color: c.textMuted),
                  ),
              ],
            ),
          ),
        ],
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
