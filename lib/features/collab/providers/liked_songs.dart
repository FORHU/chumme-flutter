import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/logger.dart';
import '../data/music_models.dart';
import '../data/music_repository.dart';

/// The songs the user liked, newest first. RN keeps these in `usePlayerStore`
/// (`likedTracks`) and persists them; here the server is the only copy and
/// this is a session cache of `GET /music/liked`.
///
/// Toggling updates the list at once and then asks the server, which toggles
/// too, and follows its answer. A failed request puts the list back.
final likedSongsProvider = NotifierProvider<LikedSongs, List<Track>>(LikedSongs.new);

/// Just the ids, for the heart buttons and the shuffle weighting.
final likedIdsProvider = Provider<Set<String>>(
  (ref) => {for (final t in ref.watch(likedSongsProvider)) t.id},
);

class LikedSongs extends Notifier<List<Track>> {
  @override
  List<Track> build() {
    // Best effort, like RN: hearts just stay empty if this fails, and the
    // Liked Songs screen refreshes on open.
    Future.microtask(() => refresh().catchError((Object e) => Log.warn('[Liked] Load failed: $e')));
    return const [];
  }

  Future<void> refresh() async {
    final liked = await ref.read(musicRepositoryProvider).liked();
    state = liked;
  }

  bool isLiked(String trackId) => state.any((t) => t.id == trackId);

  /// Returns whether [track] is liked afterwards.
  Future<bool> toggle(Track track) async {
    final before = state;
    final wasLiked = isLiked(track.id);
    state = wasLiked ? [...before.where((t) => t.id != track.id)] : [track, ...before];

    try {
      final liked = await ref.read(musicRepositoryProvider).toggleLike(track.id);
      if (liked != !wasLiked) _set(track, liked);
      return liked;
    } on Object catch (e) {
      Log.warn('[Liked] Toggle failed: $e');
      state = before;
      return wasLiked;
    }
  }

  /// Unlikes everything. The endpoint takes one id at a time, so the requests
  /// go out one after another; the list is cleared first.
  Future<void> clear() async {
    final ids = [for (final t in state) t.id];
    if (ids.isEmpty) return;
    state = const [];
    final repo = ref.read(musicRepositoryProvider);
    for (final id in ids) {
      try {
        await repo.toggleLike(id);
      } on Object catch (e) {
        Log.warn('[Liked] Unlike $id failed: $e');
      }
    }
  }

  void _set(Track track, bool liked) {
    final without = state.where((t) => t.id != track.id);
    state = liked ? [track, ...without] : [...without];
  }
}
