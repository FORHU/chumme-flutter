import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_session.dart';
import '../data/sport_engagement.dart';
import '../data/sport_models.dart';
import '../data/sports_repository.dart';

final followedTeamsProvider = AsyncNotifierProvider<FollowedTeams, List<SportTeam>>(
  FollowedTeams.new,
  retry: (_, _) => null,
);

class FollowedTeams extends AsyncNotifier<List<SportTeam>> {
  @override
  Future<List<SportTeam>> build() async {
    final userId = ref.watch(currentUserProvider.select((user) => user?.id));
    if (userId == null) return const [];
    return ref.watch(sportsRepositoryProvider).followedTeams();
  }

  Future<void> setFollowing(SportTeam team, bool following) async {
    final teamId = team.id;
    if (teamId == null) throw StateError('This team is still syncing. Try again shortly.');
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) throw StateError('Sign in to follow teams.');
    final previous = await future;
    if (!ref.mounted || ref.read(currentUserProvider)?.id != userId) return;
    await ref.read(sportsRepositoryProvider).followTeam(teamId, follow: following);
    if (!ref.mounted || ref.read(currentUserProvider)?.id != userId) return;
    final current = state.value ?? previous;
    state = AsyncData([
      for (final saved in current)
        if (saved.id != teamId) saved,
      if (following) team,
    ]);
  }
}

class FollowedMatchesOnly extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(currentUserProvider.select((user) => user?.id));
    return false;
  }

  void select(bool followedOnly) => state = followedOnly;
}

final followedMatchesOnlyProvider = NotifierProvider<FollowedMatchesOnly, bool>(
  FollowedMatchesOnly.new,
);

final leagueTeamsProvider = FutureProvider.autoDispose.family<List<SportTeam>, String>(
  (ref, leagueId) => ref.watch(sportsRepositoryProvider).teams(leagueId),
  retry: (_, _) => null,
);

final matchEngagementProvider = FutureProvider.autoDispose.family<SportEngagement, String>((
  ref,
  eventId,
) {
  ref.watch(currentUserProvider.select((user) => user?.id));
  final timer = Timer(const Duration(seconds: 30), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return ref.watch(sportsRepositoryProvider).engagement(eventId);
}, retry: (_, _) => null);
