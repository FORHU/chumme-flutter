import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/logging/logger.dart';
import '../data/circle_access.dart';
import '../data/community_repository.dart';
import '../data/community_socket.dart';
import '../data/room_category.dart';

typedef CircleBounds = ({double west, double south, double east, double north});

class CircleBrowseBounds extends Notifier<CircleBounds?> {
  @override
  CircleBounds? build() => null;

  void set(CircleBounds? bounds) {
    if (state != bounds) state = bounds;
  }
}

final circleBrowseBoundsProvider = NotifierProvider<CircleBrowseBounds, CircleBounds?>(
  CircleBrowseBounds.new,
);

class FocusedCircle extends Notifier<RoomCategory?> {
  @override
  RoomCategory? build() {
    ref.watch(currentUserProvider.select((user) => user?.id));
    return null;
  }

  void set(RoomCategory? circle) => state = circle;
}

final focusedCircleProvider = NotifierProvider<FocusedCircle, RoomCategory?>(FocusedCircle.new);

final circleOverviewProvider = FutureProvider.autoDispose<List<RoomCategory>>((ref) {
  ref.watch(currentUserProvider.select((user) => user?.id));
  return ref.watch(communityRepositoryProvider).categories();
}, retry: _noRetry);

final circleViewportProvider = FutureProvider.autoDispose<List<RoomCategory>>((ref) {
  ref.watch(currentUserProvider.select((user) => user?.id));
  final bounds = ref.watch(circleBrowseBoundsProvider);
  if (bounds == null) return <RoomCategory>[];
  return ref.watch(communityRepositoryProvider).categories(bounds: bounds);
}, retry: _noRetry);

/// Every Circle the signed-in user may see, for the Circles tab. The server
/// leaves out other people's personal Circles; the filter backs that up.
final categoriesProvider = FutureProvider.autoDispose<List<RoomCategory>>((ref) async {
  final userId = ref.watch(currentUserProvider.select((u) => u?.id));
  final overview = ref.watch(circleOverviewProvider.future);
  final nearby = ref.watch(circleViewportProvider.future);
  final focused = ref.watch(focusedCircleProvider);
  final pages = await Future.wait([overview, nearby]);
  final circles = <String, RoomCategory>{
    for (final page in pages)
      for (final circle in page) circle.id: circle,
  };
  if (focused != null) circles[focused.id] = focused;
  return circles.values.where((c) => c.isVisibleTo(userId)).toList();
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
    debounce = Timer(const Duration(milliseconds: 500), () {
      ref.invalidate(circleOverviewProvider);
      ref.invalidate(circleViewportProvider);
      ref.invalidate(categoriesProvider);
    });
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
