import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/auth/auth_session.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../community/widgets/community_state_view.dart';
import '../../moderation/data/moderation_models.dart';
import '../../moderation/providers/blocked_users_provider.dart';
import '../../moderation/widgets/block_prompts.dart';
import '../data/profile_models.dart';
import '../providers/user_profile_providers.dart';

/// Someone else's profile: photo, name, posts, and the "⋯" menu to report or
/// block them. Port of RN `app/user/[userId].tsx`. There's no follow button,
/// as in RN.
///
/// Opened from a chat message (the sender's photo or name, or "View profile"
/// in the message menu) and from the blocked list.
///
/// Changes from RN:
/// - A failed load says so and offers a retry; RN said "User not found" for
///   any error, including a dropped connection.
/// - The post count reads "20+" while more pages remain, instead of the
///   number loaded so far.
/// - Your own profile drops the menu and says it's how others see you.
class UserProfileScreen extends ConsumerWidget {
  const UserProfileScreen({super.key, required this.userId, this.username});

  final String userId;

  /// Shown in the app bar before the profile loads, when the caller knows it.
  final String? username;

  Future<void> _refresh(WidgetRef ref) async {
    await Future.wait([
      ref.refresh(publicProfileProvider(userId).future).then<void>((_) {}, onError: (_) {}),
      ref.refresh(userPostsProvider(userId).future).then<void>((_) {}, onError: (_) {}),
    ]);
  }

  void _openOptions(BuildContext context, WidgetRef ref, PublicProfile user) {
    final target = user.target;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final c = sheetContext.chumme.colors;
        final t = Theme.of(sheetContext).textTheme;
        final error = Theme.of(sheetContext).colorScheme.error;
        final blocked = ref.read(isBlockedProvider(user.id));
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(PhosphorIconsRegular.flag, color: error),
                title: Text('Report ${target.label}', style: t.bodyLarge?.copyWith(color: error)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  context.push(
                    Routes.reportLocation(
                      targetType: ReportTargetType.user,
                      targetId: user.id,
                      userId: user.id,
                      name: user.name,
                      username: user.username,
                    ),
                  );
                },
              ),
              blocked
                  ? ListTile(
                      leading: Icon(PhosphorIconsRegular.lockOpen, color: c.textSecondary),
                      title: Text('Unblock ${target.label}', style: t.bodyLarge),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        confirmUnblock(context, ref, target);
                      },
                    )
                  : ListTile(
                      leading: Icon(PhosphorIconsRegular.prohibit, color: error),
                      title: Text(
                        'Block ${target.label}',
                        style: t.bodyLarge?.copyWith(color: error),
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        confirmBlock(context, ref, target);
                      },
                    ),
              const SizedBox(height: ChummeSpace.s2),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(currentUserProvider);
    final isMe = signedIn != null && signedIn.id == userId;
    final profile = ref.watch(publicProfileProvider(userId));
    // Your own page comes from the account you're signed in with. Asking the
    // API for your own id fails with 404 on some accounts, which showed as
    // "User not found".
    final user = isMe
        ? PublicProfile(
            id: signedIn.id,
            username: signedIn.username,
            name: signedIn.name,
            avatarUrl: signedIn.avatarUrl,
          )
        : profile.value;
    final title = user?.username ?? username ?? '';

    final Widget body;
    if (userId.isEmpty) {
      body = const CommunityStateView(
        icon: PhosphorIconsRegular.userCircle,
        title: 'User not found',
      );
    } else if (user != null) {
      body = RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: _ProfileBody(user: user, isMe: isMe),
      );
    } else if (profile.hasError) {
      final e = profile.error;
      body = e is ApiException && e.statusCode == 404
          ? const CommunityStateView(
              icon: PhosphorIconsRegular.userCircle,
              title: 'User not found',
              subtitle: 'This account may have been deleted.',
            )
          : CommunityStateView(
              icon: PhosphorIconsRegular.cloudSlash,
              title: 'Couldn’t load this profile',
              subtitle: e is ApiException ? e.message : null,
              onRetry: () => ref.invalidate(publicProfileProvider(userId)),
            );
    } else {
      body = const _HeaderSkeleton();
    }

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (user != null && !isMe)
            IconButton(
              tooltip: 'More options',
              icon: const Icon(PhosphorIconsBold.dotsThree),
              onPressed: () => _openOptions(context, ref, user),
            ),
          const SizedBox(width: ChummeSpace.s1),
        ],
      ),
      body: body,
    );
  }
}

class _ProfileBody extends ConsumerWidget {
  const _ProfileBody({required this.user, required this.isMe});

  final PublicProfile user;
  final bool isMe;

  static const _gridGap = 2.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocked = !isMe && ref.watch(isBlockedProvider(user.id));
    final posts = ref.watch(userPostsProvider(user.id));
    final state = posts.value;

    final List<Widget> content;
    if (blocked) {
      content = [SliverToBoxAdapter(child: _BlockedNotice(user: user))];
    } else if (state != null && state.posts.isNotEmpty) {
      content = [
        SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: _gridGap,
            crossAxisSpacing: _gridGap,
          ),
          itemCount: state.posts.length,
          itemBuilder: (context, i) => _PostTile(post: state.posts[i]),
        ),
        SliverToBoxAdapter(
          child: _GridFooter(
            state: state,
            onRetry: () => ref.read(userPostsProvider(user.id).notifier).loadMore(),
          ),
        ),
      ];
    } else if (state != null) {
      content = [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: CommunityStateView(icon: PhosphorIconsRegular.camera, title: 'No posts yet'),
        ),
      ];
    } else if (posts.hasError) {
      content = [
        SliverFillRemaining(
          hasScrollBody: false,
          child: CommunityStateView(
            icon: PhosphorIconsRegular.cloudSlash,
            title: 'Couldn’t load posts',
            onRetry: () => ref.invalidate(userPostsProvider(user.id)),
          ),
        ),
      ];
    } else {
      content = const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(ChummeSpace.s7),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ];
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (!blocked && n.metrics.extentAfter < 600) {
          ref.read(userPostsProvider(user.id).notifier).loadMore();
        }
        return false;
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: _Header(user: user, isMe: isMe, posts: blocked ? null : state),
          ),
          ...content,
          const SliverSafeArea(
            top: false,
            sliver: SliverToBoxAdapter(child: SizedBox(height: ChummeSpace.s4)),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.user, required this.isMe, required this.posts});

  final PublicProfile user;
  final bool isMe;

  /// Null hides the count: still loading, or the profile is blocked.
  final UserPostsState? posts;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final handle = handleOf(user.username);
    final p = posts;
    final count = p == null ? null : '${p.posts.length}${p.hasMore ? '+' : ''}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ChummeSpace.s6,
        ChummeSpace.s6,
        ChummeSpace.s6,
        ChummeSpace.s4,
      ),
      child: Column(
        children: [
          ChummeAvatar(
            src: user.avatarUrl,
            name: 'Profile photo of ${user.displayName}',
            initials: ChummeAvatar.initialsOf(user.displayName),
            size: ChummeAvatarSize.xl,
            ring: true,
          ),
          const SizedBox(height: ChummeSpace.s4),
          Text(
            user.displayName,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: t.titleLarge?.copyWith(color: c.textPrimary),
          ),
          if (handle.isNotEmpty && user.displayName != user.username)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                handle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.bodyMedium?.copyWith(color: c.textMuted),
              ),
            ),
          if (isMe)
            Padding(
              padding: const EdgeInsets.only(top: ChummeSpace.s3),
              child: Text(
                'This is how others see your profile',
                textAlign: TextAlign.center,
                style: t.bodySmall?.copyWith(color: c.textMuted),
              ),
            ),
          if (count != null) ...[
            const SizedBox(height: ChummeSpace.s5),
            Semantics(
              label: '$count ${count == '1' ? 'post' : 'posts'}',
              excludeSemantics: true,
              child: Column(
                children: [
                  Text(
                    count,
                    style: t.titleMedium?.copyWith(
                      color: c.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    'POSTS',
                    style: t.labelSmall?.copyWith(color: c.textMuted, letterSpacing: 1),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: ChummeSpace.s4),
          Divider(height: 1, color: c.hairlineFaint),
        ],
      ),
    );
  }
}

/// RN shows this in place of the grid once you've blocked someone.
class _BlockedNotice extends ConsumerWidget {
  const _BlockedNotice({required this.user});

  final PublicProfile user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final pending = ref.watch(blockPendingProvider.select((ids) => ids.contains(user.id)));
    final target = user.target;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s7, vertical: ChummeSpace.s7),
      child: Column(
        spacing: ChummeSpace.s2,
        children: [
          Icon(PhosphorIconsRegular.prohibit, size: 40, color: c.textMuted),
          Text(
            'You blocked ${target.label}',
            textAlign: TextAlign.center,
            style: t.titleSmall?.copyWith(color: c.textSecondary),
          ),
          Text(
            'They can’t find your profile or message you, and you won’t see their posts.',
            textAlign: TextAlign.center,
            style: t.bodySmall?.copyWith(color: c.textMuted, height: 1.5),
          ),
          const SizedBox(height: ChummeSpace.s2),
          ChummeButton(
            label: 'Unblock',
            variant: ChummeButtonVariant.secondary,
            loading: pending,
            semanticLabel: 'Unblock ${target.label}',
            onPressed: () => confirmUnblock(context, ref, target),
          ),
        ],
      ),
    );
  }
}

class _PostTile extends StatelessWidget {
  const _PostTile({required this.post});

  final ProfilePost post;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final url = post.thumbnailUrl;
    final placeholder = Center(
      child: Icon(PhosphorIconsRegular.image, size: 24, color: c.textMuted),
    );
    final caption = post.caption?.trim() ?? '';

    return Semantics(
      image: true,
      label: [post.isVideo ? 'Video post' : 'Post', if (caption.isNotEmpty) caption].join(': '),
      excludeSemantics: true,
      child: ColoredBox(
        color: c.surfaceCard,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (url == null)
              placeholder
            else
              LayoutBuilder(
                builder: (context, box) => Image(
                  // A third of the screen, not the upload's full size.
                  image: ResizeImage.resizeIfNeeded(
                    (box.maxWidth * MediaQuery.devicePixelRatioOf(context)).round(),
                    null,
                    CachedNetworkImageProvider(url),
                  ),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => placeholder,
                ),
              ),
            if (post.isVideo)
              PositionedDirectional(
                top: 6,
                end: 6,
                child: Icon(
                  PhosphorIconsFill.play,
                  size: 14,
                  color: c.textPrimary,
                  shadows: const [Shadow(blurRadius: 4)],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GridFooter extends StatelessWidget {
  const _GridFooter({required this.state, required this.onRetry});

  final UserPostsState state;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (state.isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.all(ChummeSpace.s5),
        child: Center(
          child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }
    if (state.loadMoreFailed) {
      return Padding(
        padding: const EdgeInsets.all(ChummeSpace.s3),
        child: Center(
          child: TextButton(
            onPressed: onRetry,
            child: const Text('Couldn’t load more posts. Retry'),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

/// Photo and name placeholders while the profile loads, so the page doesn't
/// jump from a spinner to a full header.
class _HeaderSkeleton extends StatelessWidget {
  const _HeaderSkeleton();

  @override
  Widget build(BuildContext context) {
    final fill = context.chumme.colors.textPrimary.withValues(alpha: 0.08);
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(6)),
    );

    return Semantics(
      label: 'Loading profile',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(top: ChummeSpace.s6),
          child: Column(
            children: [
              Container(
                width: ChummeAvatarSize.xl,
                height: ChummeAvatarSize.xl,
                decoration: BoxDecoration(shape: BoxShape.circle, color: fill),
              ),
              const SizedBox(height: ChummeSpace.s4),
              bar(160, 20),
              const SizedBox(height: ChummeSpace.s2),
              bar(96, 14),
            ],
          ),
        ),
      ),
    );
  }
}
