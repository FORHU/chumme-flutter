import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/lyrics_alignment.dart';
import '../data/music_models.dart';
import '../data/music_repository.dart';
import '../providers/library_providers.dart';
import '../providers/liked_songs.dart';
import '../providers/player_controller.dart';
import 'artwork.dart';
import 'options_sheet.dart';

/// The ⋯ menu on a song. RN `useTrackOptions`.
///
/// [queue] is what plays after the song when Play is chosen; [playlistId] and
/// [playlistName] label it in the player. [onRemoveFromPlaylist] adds a
/// "Remove from playlist" row. Every song also gets Edit Lyrics and Delete
/// Song, which RN doesn't have; the server has the last word on whose songs
/// those go through for, and a refusal shows its message.
Future<void> showTrackOptions(
  BuildContext context,
  WidgetRef ref,
  Track track, {
  List<Track>? queue,
  String? playlistId,
  String? playlistName,
  void Function(Track track)? onRemoveFromPlaylist,
}) {
  final player = ref.read(playerProvider.notifier);
  final state = ref.read(playerProvider);
  final isCurrent = state.currentTrack?.id == track.id;
  final isLiked = ref.read(likedIdsProvider).contains(track.id);
  final messenger = ScaffoldMessenger.of(context);

  return showOptionsSheet(
    context,
    title: track.title,
    subtitle: track.artistLabel,
    artworkUrl: track.coverUrl,
    actions: [
      if (isCurrent && state.isPlaying)
        SheetAction(icon: PhosphorIconsFill.pause, label: 'Pause', onPressed: player.togglePlay)
      else if (isCurrent)
        SheetAction(icon: PhosphorIconsFill.play, label: 'Play', onPressed: player.togglePlay)
      else
        SheetAction(
          icon: PhosphorIconsFill.play,
          label: 'Play',
          onPressed: () => player.setTrack(
            track,
            queue: queue,
            playlistId: playlistId,
            playlistName: playlistName,
          ),
        ),
      SheetAction(
        icon: PhosphorIconsRegular.skipForward,
        label: 'Play Next',
        onPressed: () {
          player.playTrackNext(track);
          messenger.showSnackBar(const SnackBar(content: Text('Playing next')));
        },
      ),
      SheetAction(
        icon: PhosphorIconsRegular.listPlus,
        label: 'Add to Queue',
        onPressed: () {
          player.addToQueue(track);
          messenger.showSnackBar(const SnackBar(content: Text('Added to queue')));
        },
      ),
      SheetAction(
        icon: isLiked ? PhosphorIconsFill.heart : PhosphorIconsRegular.heart,
        label: isLiked ? 'Remove from Liked Songs' : 'Add to Liked Songs',
        onPressed: () => ref.read(likedSongsProvider.notifier).toggle(track),
      ),
      SheetAction(
        icon: PhosphorIconsRegular.plusCircle,
        label: 'Add to Playlist',
        onPressed: () => showPlaylistPicker(context, ref, track),
      ),
      SheetAction(
        icon: PhosphorIconsRegular.textAa,
        label: 'Edit Lyrics',
        onPressed: () => context.push(Routes.collabEditLyricsLocation(track.id, track.title)),
      ),
      if (onRemoveFromPlaylist != null)
        SheetAction(
          icon: PhosphorIconsRegular.trash,
          label: 'Remove from Playlist',
          destructive: true,
          onPressed: () => onRemoveFromPlaylist(track),
        ),
      SheetAction(
        icon: PhosphorIconsRegular.trash,
        label: 'Delete Song',
        destructive: true,
        onPressed: () => confirmDeleteSong(context, ref, track),
      ),
    ],
  );
}

/// Asks, then deletes [track] from the catalogue for everyone. It leaves the
/// player, the queue and every list that showed it.
Future<void> confirmDeleteSong(BuildContext context, WidgetRef ref, Track track) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Delete Song'),
      content: Text(
        'Delete "${track.title}"? It will be removed for everyone, including from '
        'playlists. This cannot be undone.',
      ),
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
    await ref.read(musicRepositoryProvider).deleteMusic(track.id);
  } on ApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return;
  }
  ref.read(playerProvider.notifier).forget(track.id);
  ref
    ..invalidate(libraryTracksProvider)
    ..invalidate(songListProvider)
    ..invalidate(trendingTracksProvider)
    ..invalidate(artistsProvider)
    ..invalidate(playlistsProvider)
    ..invalidate(playlistProvider);
  unawaited(ref.read(likedSongsProvider.notifier).refresh().catchError((Object _) {}));
  unawaited(LyricsAligner.forget(track.id));
  messenger.showSnackBar(SnackBar(content: Text('"${track.title}" deleted')));
}

/// Pick a playlist to put [track] in.
Future<void> showPlaylistPicker(BuildContext context, WidgetRef ref, Track track) {
  final messenger = ScaffoldMessenger.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => _PlaylistPicker(
      track: track,
      onPicked: (playlist) async {
        Navigator.of(sheetContext).pop();
        try {
          await ref.read(musicRepositoryProvider).addTrack(playlist.id, track.id);
          ref
            ..invalidate(playlistsProvider)
            ..invalidate(playlistProvider(playlist.id));
          messenger.showSnackBar(SnackBar(content: Text('Added to ${playlist.name}')));
        } on ApiException catch (e) {
          messenger.showSnackBar(SnackBar(content: Text(e.message)));
        }
      },
    ),
  );
}

class _PlaylistPicker extends ConsumerWidget {
  const _PlaylistPicker({required this.track, required this.onPicked});

  final Track track;
  final ValueChanged<Playlist> onPicked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final playlists = ref.watch(playlistsProvider);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s3),
              child: Text('Add "${track.title}" to', style: t.titleSmall),
            ),
            Divider(height: 1, color: c.borderSubtle),
            Flexible(
              child: playlists.when(
                loading: () => const ChummeListSkeleton(
                  label: 'Loading playlists',
                  count: 3,
                  leadingSize: 44,
                  leadingRadius: 8,
                  padding: EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(ChummeSpace.s6),
                  child: Text(
                    e is ApiException ? e.message : 'Could not load your playlists.',
                    style: t.bodyMedium?.copyWith(color: c.textMuted),
                  ),
                ),
                data: (items) => items.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(ChummeSpace.s6),
                        child: Text(
                          'You have no playlists yet. Create one from your library.',
                          style: t.bodyMedium?.copyWith(color: c.textMuted),
                        ),
                      )
                    : ListView(
                        shrinkWrap: true,
                        children: [
                          for (final p in items)
                            ListTile(
                              leading: Artwork(
                                imageUrl: p.artworkUrl,
                                size: 44,
                                radius: 8,
                                fallbackKey: p.name,
                              ),
                              title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text('${p.trackCount} songs'),
                              onTap: () => onPicked(p),
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
