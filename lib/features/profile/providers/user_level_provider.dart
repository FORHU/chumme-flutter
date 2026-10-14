import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/level_system.dart';

/// The signed-in user's level and the tallies behind it. RN `useUserLevel`.
class UserLevel {
  UserLevel({required this.activity, required this.isPlaceholder})
    : progress = LevelProgress.fromXp(activity.xp);

  final ActivityCounts activity;
  final LevelProgress progress;

  /// True while [activity] is the built-in placeholder, not API data.
  final bool isPlaceholder;
}

/// PLACEHOLDER DATA, same as RN.
///
/// Nothing on the API tallies a user's takes, chants and events yet. The
/// placeholder lives here alone, so wiring up the real counts means changing
/// this provider's body (fetch → [ActivityCounts]) and nothing on screen.
///
/// 14 takes (350) + 40 chants (600) + 7 events (350) = 1,300 XP → level 5,
/// 60% of the way to level 6.
final userLevelProvider = Provider<UserLevel>(
  (ref) => UserLevel(
    activity: const ActivityCounts(takes: 14, chants: 40, events: 7),
    isPlaceholder: true,
  ),
);
