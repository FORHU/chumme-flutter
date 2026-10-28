import 'dart:io';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/auth/app_user.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import 'profile_cover.dart';

/// Cover photo across the top, the page's sheet curving up over its lower
/// edge, and your photo sitting on the seam, with your name and handle under
/// it. The camera on the cover and a tap on the photo both edit the profile,
/// where the cover is changed; the sun/moon switches light and dark, and the
/// menu beside them holds the rest.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.user,
    required this.deviceCover,
    required this.light,
    required this.onEdit,
    required this.onMenu,
    required this.onToggleTheme,
  });

  final AppUser user;

  /// The cover kept on this phone, while the server can't store one.
  final File? deviceCover;

  /// The app is in light mode, so the theme button offers dark.
  final bool light;
  final VoidCallback onEdit;
  final VoidCallback onMenu;
  final VoidCallback onToggleTheme;

  static const _sheetRadius = 28.0;
  static const _photoSize = 104.0;

  /// How far below the status bar the sheet starts.
  static const _seamBelowStatusBar = 150.0;

  /// The cover's width over its height on this screen, to frame a new one in.
  static double coverAspectRatio(BuildContext context) =>
      MediaQuery.sizeOf(context).width /
      (MediaQuery.paddingOf(context).top + _seamBelowStatusBar + _sheetRadius);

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
    final seam = top + _seamBelowStatusBar;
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
                        colors: [ChummePalette.shadow40, ChummePalette.transparent],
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
                      // The mode it switches to, not the one you're in.
                      icon: Icon(light ? PhosphorIconsRegular.moon : PhosphorIconsRegular.sun),
                      semanticLabel: light ? 'Switch to dark mode' : 'Switch to light mode',
                      size: 40,
                      onPressed: onToggleTheme,
                    ),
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
class ProfileMenuHeading extends StatelessWidget {
  const ProfileMenuHeading({super.key, required this.user});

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
