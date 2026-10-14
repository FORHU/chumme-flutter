import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_session.dart';
import '../data/moderation_models.dart';
import '../data/moderation_repository.dart';

/// The signed-in user's blocked accounts. RN keeps these in
/// `usePrivacySettingsStore` as an on-device cache the server list replaces.
///
/// Fetched on first use and kept for the session, so "is this person
/// blocked?" is answered without a request on every profile. Rebuilt when the
/// signed-in user changes, so one account's list never shows under another.
///
/// The server call goes first and the list only changes once it succeeds, so
/// the two can't drift apart (RN `useBlockUser`).
final blockedUsersProvider = AsyncNotifierProvider<BlockedUsers, List<BlockedUser>>(
  BlockedUsers.new,
);

/// Whether [userId] is in the blocked list. False until the list has loaded.
final isBlockedProvider = Provider.family<bool, String>(
  (ref, userId) => ref.watch(blockedUsersProvider).value?.any((u) => u.id == userId) ?? false,
);

/// Ids with a block or unblock request in flight, so every button for that
/// person shows it's busy, wherever it was pressed.
final blockPendingProvider = NotifierProvider<BlockPending, Set<String>>(BlockPending.new);

class BlockPending extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void _set(String id, bool pending) => state = pending ? {...state, id} : ({...state}..remove(id));
}

class BlockedUsers extends AsyncNotifier<List<BlockedUser>> {
  ModerationRepository get _repo => ref.read(moderationRepositoryProvider);

  @override
  Future<List<BlockedUser>> build() {
    // Only the id matters: a profile edit shouldn't refetch the list.
    final userId = ref.watch(currentUserProvider.select((u) => u?.id));
    if (userId == null) return Future.value(const []);
    return _repo.blockedUsers();
  }

  /// Fetches the list again. A failure keeps the list already shown.
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future.catchError((_) => const <BlockedUser>[]);
  }

  /// Blocks [target]. Throws [ApiException] if the server refuses.
  Future<void> block(ModerationTarget target) => _run(target.id, () async {
    await _repo.block(target.id);
    final current = state.value;
    // Not loaded yet: the server's list will include them.
    if (current == null) return ref.invalidateSelf();
    state = AsyncData([BlockedUser.fromTarget(target), ...current.where((u) => u.id != target.id)]);
  });

  /// Unblocks [userId]. Throws [ApiException] if the server refuses.
  Future<void> unblock(String userId) => _run(userId, () async {
    await _repo.unblock(userId);
    final current = state.value;
    if (current == null) return ref.invalidateSelf();
    state = AsyncData(current.where((u) => u.id != userId).toList());
  });

  Future<void> _run(String id, Future<void> Function() action) async {
    final pending = ref.read(blockPendingProvider.notifier);
    pending._set(id, true);
    try {
      await action();
    } finally {
      pending._set(id, false);
    }
  }
}
