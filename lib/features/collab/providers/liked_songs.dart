import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/logging/logger.dart';
import '../../../core/storage/storage_keys.dart';
import '../data/music_models.dart';
import '../data/music_repository.dart';

/// Where the liked songs are kept between runs. Swapped for an in-memory one
/// in tests.
abstract interface class LikedSongsStore {
  Future<String?> read();
  Future<void> write(String liked);
}

class PrefsLikedSongsStore implements LikedSongsStore {
  final _prefs = SharedPreferencesAsync();

  @override
  Future<String?> read() => _prefs.getString(StorageKeys.likedSongs);

  @override
  Future<void> write(String liked) => _prefs.setString(StorageKeys.likedSongs, liked);
}

final likedSongsStoreProvider = Provider<LikedSongsStore>((ref) => PrefsLikedSongsStore());

/// The songs the user liked, newest first: RN's `likedTracks` in
/// `usePlayerStore`.
///
/// Saved on the device per account, as RN persists them, so the hearts and
/// the Liked Songs screen fill in at once and offline. `GET /music/liked`
/// then replaces the saved copy: the server has the last word (RN merges the
/// two, so a song unliked on another device stays liked).
///
/// Toggling updates the list at once and then asks the server, which toggles
/// too, and follows its answer. A failed request puts the list back and
/// rethrows; `toggleLike` in `track_options.dart` says so in a toast.
final likedSongsProvider = NotifierProvider<LikedSongs, List<Track>>(LikedSongs.new);

/// Just the ids, for the heart buttons and the shuffle weighting.
final likedIdsProvider = Provider<Set<String>>(
  (ref) => {for (final t in ref.watch(likedSongsProvider)) t.id},
);

class LikedSongs extends Notifier<List<Track>> {
  /// Whose list this is. Saves go under it, and only its own save is
  /// restored.
  String? _userId;

  /// False until the saved list has been read: saving before then would
  /// overwrite it with an empty one.
  bool _restored = false;
  String? _lastSaved;

  @override
  List<Track> build() {
    ref.listen<String?>(
      currentUserProvider.select((u) => u?.id),
      _onUserChanged,
      fireImmediately: true,
    );
    listenSelf((_, _) => _save());
    return const [];
  }

  /// The server decides which songs are liked and in what order. A song
  /// already in the list keeps its copy here: it came from a full record
  /// (the one the heart was tapped on), and the liked endpoint's can be
  /// thinner, which showed uploads as "Unknown".
  Future<void> refresh() async {
    final userId = _userId;
    final liked = await ref.read(musicRepositoryProvider).liked();
    if (!ref.mounted || _userId != userId) return;
    final held = {for (final t in state) t.id: t};
    state = [for (final t in liked) held[t.id] ?? t];
  }

  bool isLiked(String trackId) => state.any((t) => t.id == trackId);

  /// Songs whose like is on its way to the server.
  final _toggling = <String>{};

  /// Returns whether [track] is liked afterwards. Throws, with the list put
  /// back, if the server refuses. A second tap while the first is on its way
  /// is ignored: the endpoint toggles, so it would undo the first.
  Future<bool> toggle(Track track) async {
    if (!_toggling.add(track.id)) return isLiked(track.id);
    final userId = _userId;
    final before = state;
    final wasLiked = isLiked(track.id);
    state = wasLiked ? [...before.where((t) => t.id != track.id)] : [track, ...before];

    try {
      final liked = await ref.read(musicRepositoryProvider).toggleLike(track.id);
      if (liked != !wasLiked && ref.mounted && _userId == userId) _set(track, liked);
      return liked;
    } on Object catch (e) {
      Log.warn('[Liked] Toggle failed: $e');
      if (ref.mounted && _userId == userId) state = before;
      rethrow;
    } finally {
      _toggling.remove(track.id);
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

  // ── Saved list ──

  /// Another account gets an empty list, not the last one's, and then its
  /// own saved list and the server's.
  void _onUserChanged(String? previous, String? next) {
    _userId = next;
    _restored = false;
    _lastSaved = null;
    if (previous != null) state = const [];
    if (next != null) Future.microtask(() => _restore(next));
  }

  /// Puts back what [userId] had last run, then asks the server. Best effort,
  /// like RN: hearts just stay as saved if the server can't be reached, and
  /// the Liked Songs screen refreshes on open. A like made while the saved
  /// list was being read isn't replaced by it.
  Future<void> _restore(String userId) async {
    final before = state;
    String? saved;
    try {
      saved = await ref.read(likedSongsStoreProvider).read();
    } on Object catch (e) {
      Log.warn('[Liked] Could not read the saved list: $e');
    }
    if (!ref.mounted || _userId != userId) return;
    if (identical(state, before)) {
      if (saved != null) {
        try {
          final restored = _decode(jsonDecode(saved) as Json, userId);
          if (restored != null) state = restored;
        } on Object catch (e) {
          Log.warn('[Liked] Ignoring a saved list it cannot read: $e');
        }
      }
      // Already on disk, or nothing worth keeping: not written back until it
      // changes, so a new account doesn't wipe the last one's save unasked.
      _lastSaved = jsonEncode(_encode(state, userId));
    }
    _restored = true;
    _save();
    await refresh().catchError((Object e) => Log.warn('[Liked] Load failed: $e'));
  }

  void _save() {
    final userId = _userId;
    if (!ref.mounted || !_restored || userId == null) return;
    final liked = jsonEncode(_encode(state, userId));
    if (liked == _lastSaved) return;
    _lastSaved = liked;
    ref.read(likedSongsStoreProvider).write(liked).catchError((Object e) {
      _lastSaved = null;
      Log.warn('[Liked] Could not save the list: $e');
    });
  }

  Json _encode(List<Track> tracks, String userId) => {
    'userId': userId,
    'tracks': [for (final t in tracks) t.toStoredJson()],
  };

  /// Null when it's someone else's.
  List<Track>? _decode(Json saved, String userId) {
    if (saved['userId'] != userId) return null;
    return [for (final t in saved['tracks'] as List? ?? const []) Track.fromStoredJson(t as Json)];
  }
}
