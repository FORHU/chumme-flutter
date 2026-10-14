import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../data/profile_models.dart';
import '../data/profile_repository.dart';

/// Someone's profile, by id.
final publicProfileProvider = FutureProvider.autoDispose.family<PublicProfile, String>(
  (ref, userId) => ref.watch(profileRepositoryProvider).user(userId),
);

/// Someone's posts, a page at a time (RN `useInfiniteQuery` on `getPosts`).
final userPostsProvider = AsyncNotifierProvider.autoDispose
    .family<UserPosts, UserPostsState, String>(UserPosts.new);

class UserPostsState {
  const UserPostsState({
    required this.posts,
    required this.page,
    required this.hasMore,
    this.isLoadingMore = false,
    this.loadMoreFailed = false,
  });

  final List<ProfilePost> posts;

  /// The last page fetched.
  final int page;
  final bool hasMore;
  final bool isLoadingMore;

  /// The next page failed; the grid offers a retry instead of looping.
  final bool loadMoreFailed;

  UserPostsState copyWith({
    List<ProfilePost>? posts,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
    bool? loadMoreFailed,
  }) => UserPostsState(
    posts: posts ?? this.posts,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
  );
}

class UserPosts extends AsyncNotifier<UserPostsState> {
  UserPosts(this.userId);

  final String userId;

  @override
  Future<UserPostsState> build() async {
    final first = await ref.read(profileRepositoryProvider).posts(userId);
    return UserPostsState(posts: first.posts, page: 0, hasMore: first.hasMore);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.isLoadingMore) return;
    state = AsyncData(current.copyWith(isLoadingMore: true, loadMoreFailed: false));
    try {
      final next = await ref.read(profileRepositoryProvider).posts(userId, page: current.page + 1);
      if (!ref.mounted) return;
      final seen = {for (final p in current.posts) p.id};
      state = AsyncData(
        current.copyWith(
          posts: [...current.posts, ...next.posts.where((p) => !seen.contains(p.id))],
          page: next.page,
          hasMore: next.hasMore,
          isLoadingMore: false,
        ),
      );
    } on ApiException {
      if (!ref.mounted) return;
      state = AsyncData(current.copyWith(isLoadingMore: false, loadMoreFailed: true));
    }
  }
}
