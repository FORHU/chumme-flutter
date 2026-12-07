import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/storage/storage_keys.dart';
import '../../../core/auth/auth_session.dart';
import '../data/fixture_cycle.dart';
import '../data/sport_models.dart';
import '../data/sports_repository.dart';
import 'sport_engagement_providers.dart';

/// How far ahead the Sports tab lists fixtures (RN `WINDOW_DAYS`).
const fixtureWindowDays = 7;

/// Refresh even between games so kickoff and result expiry advance the cycle.
const liveRefreshInterval = Duration(seconds: 60);

final _retainedFixtureWindowProvider =
    Provider.family<RetainedFixtureWindow, ({String userId, String? leagueId, bool followedOnly})>(
      (ref, key) => RetainedFixtureWindow(),
    );

/// Leagues for the filter chips. A failure just means no chips, as in RN.
final sportLeaguesProvider = FutureProvider.autoDispose<List<SportLeague>>((ref) async {
  try {
    return await ref.watch(sportsRepositoryProvider).leagues();
  } catch (_) {
    return const [];
  }
});

/// The league chip picked, remembered across launches. Null is "All".
final selectedLeagueProvider = AsyncNotifierProvider<SelectedLeague, String?>(SelectedLeague.new);

class SelectedLeague extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async {
    try {
      final stored = (await SharedPreferences.getInstance()).getString(
        StorageKeys.sportsSelectedLeague,
      );
      return stored == null || stored.isEmpty ? null : stored;
    } catch (_) {
      return null; // unreadable storage just means no preference
    }
  }

  Future<void> select(String? leagueId) async {
    state = AsyncData(leagueId);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (leagueId == null) {
        await prefs.remove(StorageKeys.sportsSelectedLeague);
      } else {
        await prefs.setString(StorageKeys.sportsSelectedLeague, leagueId);
      }
    } catch (_) {
      // Not remembered next launch; the filter still applies now.
    }
  }
}

/// The past week through [fixtureWindowDays] ahead, for the picked league.
/// Retains the latest matchday's results until expiry or the next matchday.
final fixturesProvider = FutureProvider.autoDispose<List<SportFixture>>((ref) async {
  final timer = Timer(liveRefreshInterval, ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  final leagueId = await ref.watch(selectedLeagueProvider.future);
  final followedOnly = ref.watch(followedMatchesOnlyProvider);
  final userId = ref.watch(currentUserProvider.select((user) => user?.id)) ?? '';
  final retained = ref.watch(
    _retainedFixtureWindowProvider((
      userId: userId,
      leagueId: leagueId,
      followedOnly: followedOnly,
    )),
  );
  // A successful follow/unfollow immediately refreshes a personalized schedule.
  if (followedOnly) ref.watch(followedTeamsProvider);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final fixtures = await ref
      .watch(sportsRepositoryProvider)
      .fixtures(
        from: now.subtract(fixtureRetention),
        to: today.add(const Duration(days: fixtureWindowDays)),
        leagueId: leagueId,
        limit: 1000,
        followedOnly: followedOnly,
      );

  return retained.merge(fixtures, now: DateTime.now());
}, retry: _noRetry);

/// The screen has Retry and pull-to-refresh, so it fails straight away rather
/// than sitting on its skeleton through Riverpod's default retries.
Duration? _noRetry(int retryCount, Object error) => null;
