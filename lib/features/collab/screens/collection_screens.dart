import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/api/api_exception.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/music_models.dart';
import '../data/music_repository.dart';
import '../providers/library_providers.dart';
import '../providers/liked_songs.dart';
import '../widgets/collection_view.dart';
import '../widgets/options_sheet.dart';
import '../widgets/playlist_sheets.dart';
import 'playlist_screen.dart';

/// "34 songs • 2:05", the line under a collection's name.
String _meta(List<Track> tracks) {
  final total = tracks.fold<double>(0, (sum, t) => sum + (t.durationSeconds ?? 0));
  final count = '${tracks.length} ${tracks.length == 1 ? 'song' : 'songs'}';
  return total > 0 ? '$count • ${formatSeconds(total)}' : count;
}

/// A loading or failed collection, with a way back.
class _CollectionPlaceholder extends StatelessWidget {
  const _CollectionPlaceholder({this.error, this.onRetry});

  final Object? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.all(ChummeSpace.s4),
              child: BackHeaderButton(onPressed: () => context.pop()),
            ),
          ),
          Expanded(
            child: error == null
                ? const _CollectionSkeleton()
                : ChummeStateView(
                    icon: PhosphorIconsFill.warningCircle,
                    title: 'Something went wrong',
                    subtitle: error is ApiException
                        ? (error! as ApiException).message
                        : 'Could not load this.',
                    onRetry: onRetry,
                  ),
          ),
        ],
      ),
    ),
  );
}

/// Cover, name and songs where [CollectionView] will draw them.
class _CollectionSkeleton extends StatelessWidget {
  const _CollectionSkeleton();

  @override
  Widget build(BuildContext context) => ChummeSkeleton(
    label: 'Loading songs',
    child: SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: ChummeSpace.s2),
          const Center(child: ChummeSkeletonBar(width: 220, height: 220, radius: 14)),
          const SizedBox(height: ChummeSpace.s4),
          const ChummeSkeletonBar(width: 200, height: 28),
          const SizedBox(height: ChummeSpace.s2),
          const ChummeSkeletonBar(width: 110, height: 12),
          const SizedBox(height: ChummeSpace.s6),
          for (var i = 0; i < 5; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s2),
              child: ChummeSkeletonRow(index: i, leadingSize: 40, leadingRadius: 8),
            ),
        ],
      ),
    ),
  );
}

/// One of the user's playlists: play it, reorder and trim it, add songs, edit
/// or delete it. RN `PlaylistDetailView`.
class PlaylistDetailScreen extends ConsumerStatefulWidget {
  const PlaylistDetailScreen({super.key, required this.playlistId});

  final String playlistId;

  @override
  ConsumerState<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends ConsumerState<PlaylistDetailScreen> {
  /// What the list shows. Differs from the server's while a remove or a
  /// reorder is on its way there.
  List<Track>? _local;

  late final _provider = playlistProvider(widget.playlistId);

  Future<void> _refresh() async {
    ref
      ..invalidate(_provider)
      ..invalidate(playlistsProvider);
    await ref.read(_provider.future).then<void>((_) {}, onError: (_) {});
  }

  Future<void> _remove(Track track) async {
    final before = _local ?? ref.read(_provider).value?.tracks ?? const [];
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _local = [...before.where((t) => t.id != track.id)]);
    try {
      await ref.read(musicRepositoryProvider).removeTrack(widget.playlistId, track.id);
      ref
        ..invalidate(_provider)
        ..invalidate(playlistsProvider);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _local = before);
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    final tracks = [...?_local];
    if (oldIndex == newIndex || oldIndex >= tracks.length) return;
    final messenger = ScaffoldMessenger.of(context);
    tracks.insert(newIndex.clamp(0, tracks.length - 1), tracks.removeAt(oldIndex));
    setState(() => _local = tracks);
    try {
      await ref.read(musicRepositoryProvider).reorderTracks(widget.playlistId, [
        for (final t in tracks) t.id,
      ]);
    } on ApiException catch (e) {
      // The list shows the new order but the server kept the old one: show
      // what's really saved.
      messenger.showSnackBar(SnackBar(content: Text('Could not save the new order. ${e.message}')));
      ref.invalidate(_provider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    ref.listen(_provider, (_, next) => next.whenData((p) => setState(() => _local = p.tracks)));

    final async = ref.watch(_provider);
    final playlist = async.value;
    if (playlist == null) {
      return _CollectionPlaceholder(error: async.error, onRetry: () => ref.invalidate(_provider));
    }
    final tracks = _local ?? playlist.tracks;

    void options() => showOptionsSheet(
      context,
      title: playlist.name,
      subtitle: 'Playlist',
      artworkUrl: playlist.artworkUrl,
      actions: [
        SheetAction(
          icon: PhosphorIconsRegular.pencilSimple,
          label: 'Edit Playlist',
          onPressed: () => showEditPlaylistSheet(context, playlist),
        ),
        SheetAction(
          icon: PhosphorIconsRegular.trash,
          label: 'Delete Playlist',
          destructive: true,
          onPressed: () =>
              confirmDeletePlaylist(context, ref, playlist, onDeleted: () => context.pop()),
        ),
      ],
    );

    return CollectionView(
      title: playlist.name,
      description: playlist.description,
      meta: _meta(tracks),
      artworkUrl: playlist.artworkUrl,
      tracks: tracks,
      collectionId: playlist.id,
      onRefresh: _refresh,
      onOptions: options,
      optionsLabel: 'Playlist options',
      headerActions: [
        HeaderButton(
          icon: PhosphorIconsBold.dotsThree,
          label: 'Playlist options',
          onPressed: options,
        ),
      ],
      onReorder: _reorder,
      onRemoveTrack: _remove,
      emptyLabel: 'This playlist is empty',
      footer: Semantics(
        button: true,
        label: 'Add songs to playlist',
        excludeSemantics: true,
        child: Material(
          color: c.surfaceCard,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => showAddSongsSheet(
              context,
              playlistId: playlist.id,
              existingIds: {for (final t in tracks) t.id},
            ),
            child: SizedBox(
              height: 50,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  spacing: 10,
                  children: [
                    Icon(PhosphorIconsBold.plus, size: 16, color: c.brandPrimary),
                    Text(
                      'Add songs',
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(color: c.brandPrimary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Everything the user hearted. RN `LikedSongsDetailView`.
class LikedSongsScreen extends ConsumerStatefulWidget {
  const LikedSongsScreen({super.key});

  @override
  ConsumerState<LikedSongsScreen> createState() => _LikedSongsScreenState();
}

class _LikedSongsScreenState extends ConsumerState<LikedSongsScreen> {
  SongSort _sort = SongSort.recent;

  @override
  void initState() {
    super.initState();
    // The list is a cache; catch up with songs liked on another device.
    Future.microtask(
      () => ref.read(likedSongsProvider.notifier).refresh().catchError((Object _) {}),
    );
  }

  void _options() => showOptionsSheet(
    context,
    title: 'Liked Songs',
    subtitle: _meta(ref.read(likedSongsProvider)),
    actions: [
      for (final s in SongSort.values)
        SheetAction(
          icon: s == _sort ? PhosphorIconsBold.check : PhosphorIconsRegular.arrowsDownUp,
          label: 'Sort: ${s.label}',
          onPressed: () => setState(() => _sort = s),
        ),
      SheetAction(
        icon: PhosphorIconsRegular.heartBreak,
        label: 'Unlike all songs',
        destructive: true,
        onPressed: _confirmClear,
      ),
    ],
  );

  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Unlike all songs?'),
        content: const Text('Your Liked Songs list will be emptied.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Unlike all', style: TextStyle(color: ChummePalette.coral400)),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(likedSongsProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context) {
    // 'recent' is the order they were liked in, which is the list's own.
    final liked = ref.watch(likedSongsProvider);
    final tracks = _sort == SongSort.recent ? liked : _sort.apply(liked);

    return CollectionView(
      title: 'Liked Songs',
      meta: _meta(tracks),
      tracks: tracks,
      collectionId: 'liked-songs',
      onRefresh: () => ref.read(likedSongsProvider.notifier).refresh().catchError((Object _) {}),
      onOptions: _options,
      optionsLabel: 'Liked Songs options',
      emptyLabel: 'Songs you like will show up here',
    );
  }
}

/// An artist's songs, from the loaded library. RN `ArtistDetailView`.
class ArtistDetailScreen extends ConsumerWidget {
  const ArtistDetailScreen({super.key, required this.artistId, this.artistName});

  final String artistId;
  final String? artistName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryTracksProvider);
    final artists = ref.watch(artistsProvider).value ?? const <ArtistGroup>[];
    final tracks = (library.value ?? const <Track>[]).where((t) => t.artistId == artistId).toList();

    if (library.value == null) {
      return _CollectionPlaceholder(
        error: library.error,
        onRetry: () => ref.invalidate(libraryTracksProvider),
      );
    }
    final artist = artists.where((a) => a.id == artistId).firstOrNull;

    return CollectionView(
      title: artist?.name ?? artistName ?? tracks.firstOrNull?.artistName ?? 'Artist',
      meta: _meta(tracks),
      artworkUrl: artist?.imageUrl ?? tracks.map((t) => t.coverUrl).nonNulls.firstOrNull,
      tracks: tracks,
      collectionId: 'artist-$artistId',
      emptyLabel: 'No songs from this artist yet',
    );
  }
}

/// An album's songs. RN `AlbumDetailView`.
class AlbumDetailScreen extends ConsumerWidget {
  const AlbumDetailScreen({super.key, required this.albumId});

  final String albumId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final albums = ref.watch(albumsProvider);
    final list = albums.value;
    if (list == null) {
      return _CollectionPlaceholder(
        error: albums.error,
        onRetry: () => ref.invalidate(libraryTracksProvider),
      );
    }
    final album = list.where((a) => a.id == albumId).firstOrNull;

    return CollectionView(
      title: album?.name ?? 'Album',
      description: [?album?.artistName, ?album?.genre].join(' • '),
      meta: _meta(album?.tracks ?? const []),
      artworkUrl: album?.imageUrl,
      tracks: album?.tracks ?? const [],
      collectionId: 'album-$albumId',
      // No such album: a shared link to one that's gone.
      emptyLabel: album == null ? "This album isn't available" : 'This album has no songs',
    );
  }
}
