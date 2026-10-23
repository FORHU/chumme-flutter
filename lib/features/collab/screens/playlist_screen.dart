import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/music_models.dart';
import '../data/music_repository.dart';
import '../providers/library_providers.dart';
import '../providers/liked_songs.dart';
import '../providers/player_controller.dart';
import '../widgets/artwork.dart';
import '../widgets/library_widgets.dart';
import '../widgets/mini_player_bar.dart';
import '../widgets/options_sheet.dart';
import '../widgets/playlist_sheets.dart';
import '../widgets/track_options.dart';

enum LibraryTab { all, songs, artists, albums, playlists }

enum SongSort {
  recent('Recently Added'),
  title('Title A-Z'),
  artist('Artist A-Z');

  const SongSort(this.label);
  final String label;

  List<Track> apply(List<Track> tracks) {
    int byText(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
    return switch (this) {
      recent =>
        [...tracks]..sort(
          (a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
            a.createdAt?.millisecondsSinceEpoch ?? 0,
          ),
        ),
      title => [...tracks]..sort((a, b) => byText(a.title, b.title)),
      artist => [...tracks]..sort((a, b) => byText(a.artistLabel, b.artistLabel)),
    };
  }
}

/// "Your Library": songs, artists, albums and playlists, with a mini player
/// docked below. Port of RN `app/(tabs)/collaboration/playlist.tsx` +
/// `PlaylistScreen`.
///
/// Not ported: library search (RN `SearchOverlay`) and the coach-mark
/// tutorial. Detail views are routes here, not overlays
/// (see `router.dart`).
class PlaylistScreen extends ConsumerStatefulWidget {
  const PlaylistScreen({super.key, this.initialTab = LibraryTab.all});

  final LibraryTab initialTab;

  @override
  ConsumerState<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends ConsumerState<PlaylistScreen> {
  late LibraryTab _tab = widget.initialTab;
  SongSort _sort = SongSort.recent;

  static const _tabs = [
    (LibraryTab.all, 'All'),
    (LibraryTab.songs, 'Songs'),
    (LibraryTab.artists, 'Artists'),
    (LibraryTab.albums, 'Albums'),
    (LibraryTab.playlists, 'Playlists'),
  ];

  /// Leaving the library stops playback rather than letting it follow the user
  /// out, as RN does.
  void _back() {
    ref.read(playerProvider.notifier).stop();
    context.pop();
  }

  Future<void> _refresh() async {
    ref
      ..invalidate(playlistsProvider)
      ..invalidate(trendingTracksProvider)
      ..invalidate(libraryTracksProvider)
      ..invalidate(artistsProvider);
    await Future.wait([
      for (final f in [
        ref.read(playlistsProvider.future),
        ref.read(trendingTracksProvider.future),
        ref.read(libraryTracksProvider.future),
        ref.read(artistsProvider.future),
      ])
        f.then<void>((_) {}, onError: (_) {}),
    ]);
  }

  Future<void> _create() async {
    final created = await showCreatePlaylistSheet(context);
    if (created != null && mounted) {
      setState(() => _tab = LibraryTab.playlists);
    }
  }

  /// RN's + menu: Create Playlist or Upload Song.
  void _add() => showOptionsSheet(
    context,
    title: 'Add to your library',
    actions: [
      SheetAction(
        icon: PhosphorIconsRegular.playlist,
        label: 'Create Playlist',
        onPressed: _create,
      ),
      SheetAction(
        icon: PhosphorIconsRegular.cloudArrowUp,
        label: 'Upload Song',
        onPressed: _uploadSong,
      ),
    ],
  );

  /// The new song shows on the Songs tab, newest first.
  Future<void> _uploadSong() async {
    final track = await context.push<Track>(Routes.collabUploadSong);
    if (track != null && mounted) {
      setState(() {
        _tab = LibraryTab.songs;
        _sort = SongSort.recent;
      });
    }
  }

  void _pickSort() => showOptionsSheet(
    context,
    title: 'Sort songs by',
    actions: [
      for (final s in SongSort.values)
        SheetAction(
          icon: s == _sort ? PhosphorIconsBold.check : PhosphorIconsRegular.arrowsDownUp,
          label: s.label,
          onPressed: () => setState(() => _sort = s),
        ),
    ],
  );

  void _playlistOptions(Playlist playlist) => showOptionsSheet(
    context,
    title: playlist.name,
    subtitle: 'Playlist',
    artworkUrl: playlist.artworkUrl,
    actions: [
      SheetAction(
        icon: PhosphorIconsFill.play,
        label: 'Play',
        onPressed: () => _playPlaylist(playlist, queueOnly: false),
      ),
      SheetAction(
        icon: PhosphorIconsRegular.listPlus,
        label: 'Add to Queue',
        onPressed: () => _playPlaylist(playlist, queueOnly: true),
      ),
      SheetAction(
        icon: PhosphorIconsRegular.trash,
        label: 'Delete',
        destructive: true,
        onPressed: () => confirmDeletePlaylist(context, ref, playlist),
      ),
    ],
  );

  /// The list endpoint doesn't always carry tracks, so fetch them.
  Future<void> _playPlaylist(Playlist playlist, {required bool queueOnly}) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final tracks = (await ref.read(musicRepositoryProvider).playlist(playlist.id)).tracks;
      final player = ref.read(playerProvider.notifier);
      if (queueOnly) {
        tracks.forEach(player.addToQueue);
        messenger.showSnackBar(
          SnackBar(content: Text('Added ${tracks.length} songs to the queue')),
        );
      } else if (tracks.isNotEmpty) {
        player.setTrack(
          tracks.first,
          queue: tracks,
          playlistId: playlist.id,
          playlistName: playlist.name,
        );
      }
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    final playlists = ref.watch(playlistsProvider);
    final trending = ref.watch(trendingTracksProvider);
    final library = ref.watch(libraryTracksProvider);
    final artists = ref.watch(artistsProvider);
    final albums = ref.watch(albumsProvider);

    // Offline, every query fails with the same message; one is enough to show.
    final error = [playlists, trending, library, artists].map((q) => q.error).nonNulls.firstOrNull;

    final likedCount = ref.watch(likedSongsProvider.select((l) => l.length));
    final history = ref.watch(playerProvider.select((s) => s.history));
    final recent = _recentlyPlayed(history);

    final playlistList = _PlaylistList(
      playlists: playlists,
      likedCount: likedCount,
      onOptions: _playlistOptions,
    );

    Widget scrolling(List<Widget> children) => RefreshIndicator(
      color: c.brandPrimary,
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.only(bottom: ChummeSpace.s4),
        children: children,
      ),
    );

    final body = switch (_tab) {
      LibraryTab.all => scrolling([
        const SectionTitleRow(title: 'Recently Played'),
        Shelf(
          height: 200,
          children: [
            ShelfCard(
              title: 'Liked Songs',
              subtitle: ' ',
              semanticLabel: 'Liked Songs',
              onPressed: () => context.push(Routes.collabLiked),
              cover: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  color: context.chumme.fills.brandBtn,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(PhosphorIconsFill.heart, size: 44, color: c.textOnBrand),
              ),
            ),
            for (final track in recent)
              ShelfCard(
                title: track.title,
                subtitle: track.artistLabel,
                semanticLabel: 'Play ${track.title}',
                onPressed: () => ref.read(playerProvider.notifier).setTrack(track, queue: recent),
                cover: Artwork(
                  imageUrl: track.coverUrl,
                  size: 140,
                  radius: 10,
                  fallbackKey: track.title,
                ),
              ),
          ],
        ),
        const SectionTitleRow(title: 'Songs'),
        // Trending is empty until songs get plays; RN then shows nothing here.
        // Fall back to the library so the section isn't blank.
        _TrackList(
          tracks: switch (trending) {
            AsyncData(value: []) => library,
            _ => trending,
          },
          take: 5,
          onPlay: (track, queue) => ref.read(playerProvider.notifier).setTrack(track, queue: queue),
        ),
        const SectionTitleRow(title: 'Artists'),
        artists.maybeWhen(
          data: (items) => Shelf(
            height: 184,
            children: [for (final a in items) _ArtistCard(artist: a, size: 120)],
          ),
          orElse: () => const SizedBox(height: 184),
        ),
        const SectionTitleRow(title: 'Albums'),
        albums.maybeWhen(
          data: (items) => Shelf(
            height: 200,
            children: [for (final a in items) _AlbumCard(album: a, size: 140)],
          ),
          orElse: () => const SizedBox(height: 200),
        ),
        const SectionTitleRow(title: 'Playlists'),
        playlistList,
      ]),
      LibraryTab.songs => Column(
        children: [
          SectionTitleRow(
            title: 'Songs',
            trailing: Semantics(
              button: true,
              label: 'Sort songs by ${_sort.label}. Change sort order',
              excludeSemantics: true,
              child: Material(
                color: c.surfaceCard,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: c.hairlineLight),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _pickSort,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Text(_sort.label, style: t.labelMedium?.copyWith(fontSize: 12)),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: c.brandPrimary,
              onRefresh: _refresh,
              child: library.when(
                loading: () => const ChummeListSkeleton(
                  label: 'Loading songs',
                  padding: EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
                ),
                error: (_, _) => const SizedBox.shrink(),
                data: (items) {
                  final sorted = _sort.apply(items);
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
                    itemCount: sorted.length,
                    itemBuilder: (context, i) => _LibrarySong(track: sorted[i], queue: sorted),
                  );
                },
              ),
            ),
          ),
        ],
      ),
      LibraryTab.artists => RefreshIndicator(
        color: c.brandPrimary,
        onRefresh: _refresh,
        child: artists.maybeWhen(
          data: (items) => GridView.count(
            crossAxisCount: 2,
            childAspectRatio: 0.9,
            padding: const EdgeInsets.all(ChummeSpace.s4),
            children: [for (final a in items) Center(child: _ArtistCard(artist: a, size: 100))],
          ),
          orElse: () => const ShelfGridSkeleton(
            label: 'Loading artists',
            size: 100,
            aspectRatio: 0.9,
            round: true,
          ),
        ),
      ),
      LibraryTab.albums => RefreshIndicator(
        color: c.brandPrimary,
        onRefresh: _refresh,
        child: albums.maybeWhen(
          data: (items) => GridView.count(
            crossAxisCount: 2,
            childAspectRatio: 0.8,
            padding: const EdgeInsets.all(ChummeSpace.s4),
            children: [for (final a in items) Center(child: _AlbumCard(album: a, size: 110))],
          ),
          orElse: () =>
              const ShelfGridSkeleton(label: 'Loading albums', size: 110, aspectRatio: 0.8),
        ),
      ),
      LibraryTab.playlists => scrolling([const SizedBox(height: ChummeSpace.s2), playlistList]),
    };

    return Scaffold(
      body: ChummeAmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ChummeSpace.s4,
                  ChummeSpace.s2,
                  ChummeSpace.s4,
                  ChummeSpace.s2,
                ),
                child: Row(
                  spacing: ChummeSpace.s2,
                  children: [
                    ChummeIconButton(
                      size: 40,
                      semanticLabel: 'Back',
                      onPressed: _back,
                      icon: const Icon(PhosphorIconsBold.caretLeft),
                    ),
                    Expanded(child: Text('Your Library', style: t.titleLarge)),
                    ChummeIconButton(
                      size: 38,
                      tone: ChummeIconButtonTone.brand,
                      semanticLabel: 'Create playlist or upload song',
                      onPressed: _add,
                      icon: const Icon(PhosphorIconsBold.plus),
                    ),
                  ],
                ),
              ),
              LibraryTabBar<LibraryTab>(
                tabs: _tabs,
                selected: _tab,
                onSelected: (tab) => setState(() => _tab = tab),
              ),
              if (error != null) LoadErrorBanner(error: error, onRetry: _refresh),
              Expanded(child: body),
              const MiniPlayerBar(),
            ],
          ),
        ),
      ),
    );
  }

  /// The last tracks that played, newest first, each once. RN reads the
  /// player's history the same way.
  List<Track> _recentlyPlayed(List<Track> history) {
    final seen = <String>{};
    return [
      for (final t in history.reversed.take(recentlyPlayedLimit))
        if (seen.add(t.id)) t,
    ];
  }
}

/// Asks, then deletes. Stops the player if it was playing from this playlist.
Future<void> confirmDeletePlaylist(
  BuildContext context,
  WidgetRef ref,
  Playlist playlist, {
  VoidCallback? onDeleted,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Delete Playlist'),
      content: Text('Are you sure you want to delete "${playlist.name}"? This cannot be undone.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Delete', style: TextStyle(color: ChummePalette.coral400)),
        ),
      ],
    ),
  );
  if (ok != true) return;

  try {
    await ref.read(musicRepositoryProvider).deletePlaylist(playlist.id);
    ref.invalidate(playlistsProvider);
    final player = ref.read(playerProvider.notifier);
    if (ref.read(playerProvider).activePlaylistId == playlist.id) {
      player.stop();
      player.clearTrack();
      player.clearQueue();
    }
    onDeleted?.call();
  } on ApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

class _PlaylistList extends StatelessWidget {
  const _PlaylistList({required this.playlists, required this.likedCount, required this.onOptions});

  final AsyncValue<List<Playlist>> playlists;
  final int likedCount;
  final ValueChanged<Playlist> onOptions;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
      child: Column(
        spacing: 14,
        children: [
          PlaylistRow(
            title: 'Liked Songs',
            meta: '$likedCount songs',
            isLiked: true,
            onPressed: () => context.push(Routes.collabLiked),
          ),
          ...playlists.when(
            loading: () => [
              for (var i = 0; i < 4; i++)
                Container(
                  height: 64,
                  decoration: BoxDecoration(
                    color: ChummePalette.grey870,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
            ],
            // The banner above says why; no rows is honest.
            error: (_, _) => const <Widget>[],
            data: (items) => [
              for (final p in items)
                PlaylistRow(
                  title: p.name,
                  meta: 'Playlist • ${p.trackCount} songs',
                  imageUrl: p.artworkUrl,
                  onPressed: () => context.push(Routes.collabPlaylistLocation(p.id)),
                  onOptions: () => onOptions(p),
                ),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(ChummeSpace.s4),
                  child: Text(
                    'No playlists yet. Tap + to make one.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.textMuted),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The first [take] of an async song list, as rows.
class _TrackList extends ConsumerWidget {
  const _TrackList({required this.tracks, required this.onPlay, this.take});

  final AsyncValue<List<Track>> tracks;
  final int? take;
  final void Function(Track track, List<Track> queue) onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
    child: Column(
      children: tracks.maybeWhen(
        data: (items) => [
          for (final track in take == null ? items : items.take(take!))
            _LibrarySong(track: track, queue: items, onPlay: onPlay),
        ],
        orElse: () => const <Widget>[],
      ),
    ),
  );
}

class _LibrarySong extends ConsumerWidget {
  const _LibrarySong({required this.track, required this.queue, this.onPlay});

  final Track track;
  final List<Track> queue;
  final void Function(Track track, List<Track> queue)? onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SongRow(
    track: track,
    onPressed: () => onPlay != null
        ? onPlay!(track, queue)
        : ref.read(playerProvider.notifier).setTrack(track, queue: queue),
    onOptions: () => showTrackOptions(context, ref, track, queue: queue),
  );
}

class _ArtistCard extends StatelessWidget {
  const _ArtistCard({required this.artist, required this.size});

  final ArtistGroup artist;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: 'Open artist ${artist.name}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => context.push(Routes.collabArtistLocation(artist.id, artist.name)),
        borderRadius: BorderRadius.circular(size / 2),
        child: SizedBox(
          width: size,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ArtworkCircle(imageUrl: artist.imageUrl, size: size, fallbackKey: artist.name),
              const SizedBox(height: 10),
              Text(
                artist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: t.labelLarge?.copyWith(fontSize: 14),
              ),
              const SizedBox(height: 4),
              Text('Artist', style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.album, required this.size});

  final AlbumGroup album;
  final double size;

  @override
  Widget build(BuildContext context) => ShelfCard(
    width: size,
    title: album.name,
    subtitle: album.artistName ?? '',
    semanticLabel: 'Open album ${album.name}',
    onPressed: () => context.push(Routes.collabAlbumLocation(album.id)),
    cover: Artwork(imageUrl: album.imageUrl, size: size, radius: 10, fallbackKey: album.name),
  );
}
