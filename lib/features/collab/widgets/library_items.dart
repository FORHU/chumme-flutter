import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/music_models.dart';
import '../providers/player_controller.dart';
import 'artwork.dart';
import 'library_widgets.dart';
import 'track_options.dart';

/// The first [take] of an async song list, as rows.
class LibraryTrackList extends ConsumerWidget {
  const LibraryTrackList({super.key, required this.tracks, required this.onPlay, this.take});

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
            LibrarySong(track: track, queue: items, onPlay: onPlay),
        ],
        orElse: () => const <Widget>[],
      ),
    ),
  );
}

/// A song in the library: plays with [queue] after it, ⋯ for its options.
class LibrarySong extends ConsumerWidget {
  const LibrarySong({super.key, required this.track, required this.queue, this.onPlay});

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

class ArtistCard extends StatelessWidget {
  const ArtistCard({super.key, required this.artist, required this.size});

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
                style: t.labelLarge?.copyWith(fontSize: ChummeType.body),
              ),
              const SizedBox(height: 4),
              Text(
                'Artist',
                style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: ChummeType.bodySm),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AlbumCard extends StatelessWidget {
  const AlbumCard({super.key, required this.album, required this.size});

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
