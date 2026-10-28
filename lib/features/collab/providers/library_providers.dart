import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/music_models.dart';
import '../data/music_repository.dart';

/// Riverpod 3 retries a failed provider up to 10 times, showing it as loading
/// the whole time. These screens have Retry and pull-to-refresh, so they fail
/// straight away. Same as `circles_providers.dart`.
Duration? _noRetry(int retryCount, Object error) => null;

/// Every song the user can pick for a room, repeats collapsed. RN
/// `useMusics()` + the dedupe in `song-list.tsx`.
///
/// Capped at 100 like the library: the search box filters what's loaded, and
/// the server's default page would leave it a handful of songs.
final songListProvider = FutureProvider.autoDispose<List<Track>>(
  (ref) async => dedupeTracks(await ref.watch(musicRepositoryProvider).musics(limit: 100)),
  retry: _noRetry,
);

/// The Playlist screen's data, loaded separately so one failing doesn't blank
/// the others. RN `useMusicLibrary`.
///
/// Every song on the server, not RN's first 100. Karaoke tracks are left out,
/// as RN's `filterMusicOnly` does: they belong to Crowdsinging, not the player.
final libraryTracksProvider = FutureProvider.autoDispose<List<Track>>(
  (ref) => ref.watch(musicRepositoryProvider).allMusics(allowKaraoke: false),
  retry: _noRetry,
);

final trendingTracksProvider = FutureProvider.autoDispose<List<Track>>(
  (ref) => ref.watch(musicRepositoryProvider).trending(),
  retry: _noRetry,
);

/// The server's artists, plus the ones only named in song titles ("Artist -
/// Song"), which have no record to list. If the library fails, the server's
/// list still shows; its banner says why.
final artistsProvider = FutureProvider.autoDispose<List<ArtistGroup>>((ref) async {
  final library = ref
      .watch(libraryTracksProvider.future)
      .then<List<Track>?>((t) => t, onError: (Object _) => null);
  final server = await ref.watch(musicRepositoryProvider).artistsWithMusic();
  return withTitleArtists(server, await library ?? const []);
}, retry: _noRetry);

/// The playlist endpoints don't send a song's file metadata, where an upload
/// keeps the picture embedded in it, so songs there take a missing cover from
/// the library's copy. If the library fails they're left as they are.
Future<List<Playlist>> _withLibraryCovers(Ref ref, List<Playlist> playlists) async {
  final library = await ref
      .watch(libraryTracksProvider.future)
      .then<List<Track>?>((t) => t, onError: (Object _) => null);
  if (library == null) return playlists;
  final covers = {for (final t in library) t.id: ?t.coverUrl};
  return [
    for (final p in playlists)
      p.withTracks([
        for (final t in p.tracks) t.coverUrl == null ? t.withCover(covers[t.id]) : t,
      ]),
  ];
}

final playlistsProvider = AsyncNotifierProvider.autoDispose<Playlists, List<Playlist>>(
  Playlists.new,
  retry: _noRetry,
);

class Playlists extends AsyncNotifier<List<Playlist>> {
  @override
  Future<List<Playlist>> build() async =>
      _withLibraryCovers(ref, await ref.watch(musicRepositoryProvider).playlists());

  /// Shows [change] to playlist [id] before the server has it. Nothing until
  /// the list has loaded. `playlist_edits.dart` uses it.
  void edit(String id, Playlist Function(Playlist playlist) change) {
    final playlists = state.value;
    if (playlists == null) return;
    state = AsyncData([for (final p in playlists) p.id == id ? change(p) : p]);
  }
}

/// One playlist with its tracks.
final playlistProvider = AsyncNotifierProvider.autoDispose.family<PlaylistDetail, Playlist, String>(
  PlaylistDetail.new,
  retry: _noRetry,
);

class PlaylistDetail extends AsyncNotifier<Playlist> {
  PlaylistDetail(this.id);

  final String id;

  @override
  Future<Playlist> build() async =>
      (await _withLibraryCovers(ref, [await ref.watch(musicRepositoryProvider).playlist(id)])).single;

  /// Shows [change] before the server has it. Nothing until the playlist has
  /// loaded. `playlist_edits.dart` uses it.
  void edit(Playlist Function(Playlist playlist) change) {
    final playlist = state.value;
    if (playlist != null) state = AsyncData(change(playlist));
  }
}

/// Albums, grouped from the library's tracks.
final albumsProvider = Provider.autoDispose<AsyncValue<List<AlbumGroup>>>(
  (ref) => ref.watch(libraryTracksProvider).whenData(groupAlbums),
);

/// A played-recently shelf: the last tracks that finished, newest first. RN
/// reads it from the player's history.
const recentlyPlayedLimit = 10;
