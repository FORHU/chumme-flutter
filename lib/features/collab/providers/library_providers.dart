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

final playlistsProvider = FutureProvider.autoDispose<List<Playlist>>(
  (ref) => ref.watch(musicRepositoryProvider).playlists(),
  retry: _noRetry,
);

/// One playlist with its tracks.
final playlistProvider = FutureProvider.autoDispose.family<Playlist, String>(
  (ref, id) => ref.watch(musicRepositoryProvider).playlist(id),
  retry: _noRetry,
);

/// Albums, grouped from the library's tracks.
final albumsProvider = Provider.autoDispose<AsyncValue<List<AlbumGroup>>>(
  (ref) => ref.watch(libraryTracksProvider).whenData(groupAlbums),
);

/// A played-recently shelf: the last tracks that finished, newest first. RN
/// reads it from the player's history.
const recentlyPlayedLimit = 10;
