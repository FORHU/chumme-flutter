import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/storage/storage_keys.dart';
import '../data/sport_models.dart';
import '../data/sports_repository.dart';

/// How far ahead the Sports tab lists fixtures (RN `WINDOW_DAYS`).
const fixtureWindowDays = 7;

/// While anything is live the list refetches this often, so clocks and
/// scores move without a pull (RN `LIVE_REFRESH_MS`).
const liveRefreshInterval = Duration(seconds: 60);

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

/// Yesterday (from local midnight) through [fixtureWindowDays] ahead, for the
/// picked league. Refetches on its own every [liveRefreshInterval] while a
/// match is live; a failed background refetch keeps the last list.
final fixturesProvider = FutureProvider.autoDispose<List<SportFixture>>((ref) async {
  final leagueId = await ref.watch(selectedLeagueProvider.future);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final fixtures = await ref
      .watch(sportsRepositoryProvider)
      .fixtures(
        from: DateTime(now.year, now.month, now.day - 1),
        to: today.add(const Duration(days: fixtureWindowDays)),
        leagueId: leagueId,
      );

  if (fixtures.any((f) => f.isLive)) {
    final timer = Timer(liveRefreshInterval, ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }
  return fixtures;
}, retry: _noRetry);

/// The screen has Retry and pull-to-refresh, so it fails straight away rather
/// than sitting on its skeleton through Riverpod's default retries.
Duration? _noRetry(int retryCount, Object error) => null;
