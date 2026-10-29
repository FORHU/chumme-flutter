import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/logging/logger.dart';
import '../data/circle_access.dart';
import '../data/community_repository.dart';
import '../data/community_socket.dart';
import '../data/room_category.dart';

/// Every Circle the signed-in user may see, for the Circles tab. The server
/// leaves out other people's personal Circles; the filter backs that up.
final categoriesProvider = FutureProvider.autoDispose<List<RoomCategory>>((ref) async {
  final userId = ref.watch(currentUserProvider.select((u) => u?.id));
  final circles = await ref.watch(communityRepositoryProvider).categories();
  return circles.where((c) => c.isVisibleTo(userId)).toList();
}, retry: _noRetry);

/// Who the owner let into a personal Circle.
final circleGuestsProvider = FutureProvider.autoDispose.family<List<CircleGuest>, String>(
  (ref, circleId) => ref.watch(communityRepositoryProvider).categoryAccess(circleId),
  retry: _noRetry,
);

/// The rooms in one Circle.
final subcategoriesProvider = FutureProvider.autoDispose.family<List<RoomSubCategory>, String>(
  (ref, categoryId) => ref.watch(communityRepositoryProvider).subcategories(categoryId),
  retry: _noRetry,
);

/// Riverpod 3 retries a failed provider up to 10 times by default, showing
/// it as loading the whole time: offline, the list would sit on its skeleton
/// for ~40s before the error. These screens have Retry and pull-to-refresh,
/// so they fail straight away.
Duration? _noRetry(int retryCount, Object error) => null;

/// Watch from a Circles screen to refetch when someone else creates, edits or
/// deletes a Circle or a room. RN does this in `community/index.tsx` and
/// `subcategory.tsx`.
///
/// Category events are coalesced over 500ms, as in RN: a bulk edit sends a
/// burst, and one refetch covers it.
final circleLiveUpdatesProvider = Provider.autoDispose<void>((ref) {
  RoomSocket? socket;
  Timer? debounce;
  var disposed = false;

  void categoriesChanged(dynamic _) {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 500), () => ref.invalidate(categoriesProvider));
  }

  // Invalidates every Circle's list; only the open ones refetch.
  void subcategoriesChanged(dynamic _) => ref.invalidate(subcategoriesProvider);

  final handlers = <String, SocketHandler>{
    CommunityEvents.categoryCreated: categoriesChanged,
    CommunityEvents.categoryUpdated: categoriesChanged,
    CommunityEvents.categoryDeleted: categoriesChanged,
    CommunityEvents.subcategoryCreated: subcategoriesChanged,
    CommunityEvents.subcategoryUpdated: subcategoriesChanged,
    CommunityEvents.subcategoryDeleted: subcategoriesChanged,
  };

  ref.onDispose(() {
    disposed = true;
    debounce?.cancel();
    final s = socket;
    if (s != null) handlers.forEach(s.off);
  });

  ref
      .read(ensureRoomSocketProvider)()
      .then((s) {
        if (disposed) return;
        socket = s;
        handlers.forEach(s.on);
      })
      .catchError((Object e, StackTrace st) => Log.error('[Circles] Socket setup failed', e, st));
});
