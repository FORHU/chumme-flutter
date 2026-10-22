import 'room_category.dart';

/// Circles matching [query] for the search screen (RN `CircleSearchModal`):
/// exact name first, then names starting with it, then names or tags
/// containing it; busiest first within each. Empty query: none.
List<RoomCategory> searchCircles(Iterable<RoomCategory> circles, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  int rank(RoomCategory c) {
    final name = c.name.toLowerCase();
    if (name == q) return 0;
    if (name.startsWith(q)) return 1;
    return 2;
  }

  return circles.where((c) => c.matches(q)).toList()..sort(
    (a, b) => rank(a) != rank(b)
        ? rank(a) - rank(b)
        : b.membersCount != a.membersCount
        ? b.membersCount - a.membersCount
        : a.name.compareTo(b.name),
  );
}

/// What the search shows before anything is typed: the busiest Circles. RN
/// labels these by activity, not nearness; nothing here knows where anyone is.
List<RoomCategory> busiestCircles(Iterable<RoomCategory> circles, {int count = 4}) =>
    (circles.toList()..sort((a, b) => b.membersCount - a.membersCount)).take(count).toList();
