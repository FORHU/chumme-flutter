import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/dialogs.dart';
import '../../../ds/sheets.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/lyrics_alignment.dart';
import '../data/music_models.dart';
import '../data/music_repository.dart';
import '../providers/library_providers.dart';
import '../providers/liked_songs.dart';
import '../providers/player_controller.dart';
import '../providers/playlist_edits.dart';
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
          messenger.toast('Playing next');
        },
      ),
      SheetAction(
        icon: PhosphorIconsRegular.listPlus,
        label: 'Add to Queue',
        onPressed: () {
          player.addToQueue(track);
          messenger.toast('Added to queue');
        },
      ),
      SheetAction(
        icon: isLiked ? PhosphorIconsFill.heart : PhosphorIconsRegular.heart,
        label: isLiked ? 'Remove from Liked Songs' : 'Add to Liked Songs',
        onPressed: () => toggleLike(context, ref, track),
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

/// Likes or unlikes [track]. The heart changes at once; if the server
/// refuses, it goes back and a toast says so. An unlike offers Undo.
Future<void> toggleLike(BuildContext context, WidgetRef ref, Track track) async {
  final messenger = ScaffoldMessenger.of(context);
  // The app's container, not [ref]: Undo can come after this widget has gone.
  final container = ProviderScope.containerOf(context, listen: false);
  final wasLiked = ref.read(likedIdsProvider).contains(track.id);

  Future<bool> toggle() async {
    try {
      await container.read(likedSongsProvider.notifier).toggle(track);
      return true;
    } on Object catch (e) {
      final liked = container.read(likedIdsProvider).contains(track.id);
      final what = liked
          ? 'Could not remove "${track.title}" from Liked Songs.'
          : 'Could not add "${track.title}" to Liked Songs.';
      messenger.toast(e is ApiException ? '$what ${errorMessage(e)}' : what);
      return false;
    }
  }

  if (await toggle() && wasLiked) {
    messenger.undoToast('Removed "${track.title}" from Liked Songs', toggle);
  }
}

/// Asks, then deletes [track] from the catalogue for everyone. It leaves the
/// player, the queue and every list that showed it.
Future<void> confirmDeleteSong(BuildContext context, WidgetRef ref, Track track) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok = await showChummeConfirm(
    context,
    title: 'Delete Song',
    message:
        'Delete "${track.title}"? It will be removed for everyone, including from '
        'playlists. This cannot be undone.',
    confirmLabel: 'Delete',
    destructive: true,
  );
  if (!ok) return;

  try {
    await ref.read(musicRepositoryProvider).deleteMusic(track.id);
  } on ApiException catch (e) {
    messenger.toast(errorMessage(e));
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
  messenger.toast('"${track.title}" deleted');
}

/// Pick a playlist to put [track] in. It shows there at once; if the server
/// refuses, it comes off again and a toast says so.
Future<void> showPlaylistPicker(BuildContext context, WidgetRef ref, Track track) {
  final messenger = ScaffoldMessenger.of(context);
  final edits = ref.read(playlistEditsProvider);
  return showChummeSheet<void>(
    context,
    maxHeightFactor: 0.7,
    builder: (sheetContext) => _PlaylistPicker(
      track: track,
      onPicked: (playlist) async {
        Navigator.of(sheetContext).pop();
        messenger.toast('Added to ${playlist.name}');
        try {
          await edits.add(playlist.id, [track]);
        } on Object catch (e) {
          final what = 'Could not add "${track.title}" to ${playlist.name}.';
          messenger.toast(e is ApiException ? '$what ${errorMessage(e)}' : what);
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

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s3),
          child: Text(
            'Add "${track.title}" to',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: t.titleSmall,
          ),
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
                errorMessage(e, fallback: 'Could not load your playlists.'),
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
    );
  }
}
