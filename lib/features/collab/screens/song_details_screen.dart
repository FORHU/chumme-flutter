import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../providers/liked_songs.dart';
import '../providers/player_controller.dart';
import '../widgets/artwork.dart';
import '../widgets/queue_sheet.dart';
import '../widgets/seek_bar.dart';
import '../widgets/track_options.dart';

/// The full-screen music player. Port of RN `app/(tabs)/collaboration/
/// song-details.tsx` / `FullScreenMusicPlayer`.
///
/// Reads and drives [playerProvider]; it owns nothing, so leaving it keeps the
/// music going.
class SongDetailsScreen extends ConsumerWidget {
  const SongDetailsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = ref.watch(playerProvider.select((s) => s.currentTrack));
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    if (track == null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: ChummeSpace.s3,
              children: [
                Text('Nothing is playing', style: t.titleSmall),
                FilledButton(onPressed: () => context.pop(), child: const Text('Go back')),
              ],
            ),
          ),
        ),
      );
    }

    final player = ref.read(playerProvider.notifier);
    final playlistName = ref.watch(playerProvider.select((s) => s.activePlaylistName));
    final isLoaded = ref.watch(playerProvider.select((s) => s.isLoaded));
    final hasError = ref.watch(playerProvider.select((s) => s.hasError));
    final isCued = ref.watch(playerProvider.select((s) => s.isCued));
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));
    final isShuffled = ref.watch(playerProvider.select((s) => s.isShuffled));
    final repeat = ref.watch(playerProvider.select((s) => s.repeatMode));
    final isLiked = ref.watch(likedIdsProvider.select((ids) => ids.contains(track.id)));

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, ChummeSpace.s5),
          children: [
            Row(
              spacing: 10,
              children: [
                _TopButton(
                  icon: PhosphorIconsBold.caretDown,
                  label: 'Minimise player',
                  onPressed: () => context.pop(),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        'PLAYING FROM PLAYLIST',
                        style: t.labelSmall?.copyWith(
                          color: c.textMuted,
                          fontSize: ChummeType.caption,
                          letterSpacing: 1.2,
                        ),
                      ),
                      Text(
                        playlistName ?? 'Music Library',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.labelMedium?.copyWith(fontSize: ChummeType.bodySm),
                      ),
                    ],
                  ),
                ),
                _TopButton(
                  icon: PhosphorIconsBold.queue,
                  label: 'Open queue',
                  onPressed: () => showQueueSheet(context),
                ),
                _TopButton(
                  icon: PhosphorIconsBold.dotsThree,
                  label: 'More options',
                  onPressed: () => showTrackOptions(context, ref, track),
                ),
              ],
            ),
            const SizedBox(height: ChummeSpace.s4),
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  LayoutBuilder(
                    builder: (context, box) => Hero(
                      tag: nowPlayingArtworkTag,
                      child: Artwork(
                        imageUrl: track.coverUrl,
                        size: box.maxWidth,
                        fallbackKey: track.title,
                      ),
                    ),
                  ),
                  if (hasError)
                    _ArtworkOverlay(label: 'Tap to retry', onPressed: player.retryLoad)
                  else if (!isLoaded && !isCued)
                    const _ArtworkOverlay(label: 'Loading…'),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              spacing: ChummeSpace.s3,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.titleLarge,
                      ),
                      Text(
                        track.artistLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodyMedium?.copyWith(color: c.textMuted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: isLiked ? 'Unlike song' : 'Like song',
                  iconSize: 26,
                  color: isLiked ? c.brandPrimary : c.textMuted,
                  onPressed: () => toggleLike(context, ref, track),
                  icon: Icon(isLiked ? PhosphorIconsFill.heart : PhosphorIconsRegular.heart),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const _PlayerSeekBar(),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: isShuffled ? 'Turn shuffle off' : 'Turn shuffle on',
                  isSelected: isShuffled,
                  color: isShuffled ? c.brandPrimary : c.textMuted,
                  onPressed: player.toggleShuffle,
                  icon: const Icon(PhosphorIconsBold.shuffle),
                ),
                IconButton(
                  tooltip: 'Previous track',
                  iconSize: 30,
                  onPressed: player.playPrevious,
                  icon: const Icon(PhosphorIconsFill.skipBack),
                ),
                _PlayButton(isPlaying: isPlaying, title: track.title, onPressed: player.togglePlay),
                IconButton(
                  tooltip: 'Next track',
                  iconSize: 30,
                  onPressed: player.playNext,
                  icon: const Icon(PhosphorIconsFill.skipForward),
                ),
                IconButton(
                  tooltip: switch (repeat) {
                    PlayerRepeat.off => 'Repeat off. Activate to repeat the queue',
                    PlayerRepeat.all => 'Repeating queue. Activate to repeat this track only',
                    PlayerRepeat.one => 'Repeating this track. Activate to turn repeat off',
                  },
                  isSelected: repeat != PlayerRepeat.off,
                  color: repeat == PlayerRepeat.off ? c.textMuted : c.brandPrimary,
                  onPressed: player.toggleRepeat,
                  icon: Icon(
                    repeat == PlayerRepeat.one
                        ? PhosphorIconsBold.repeatOnce
                        : PhosphorIconsBold.repeat,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const _UpNext(),
          ],
        ),
      ),
    );
  }
}

class _TopButton extends StatelessWidget {
  const _TopButton({required this.icon, required this.label, required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: label,
    onPressed: onPressed,
    iconSize: 22,
    style: IconButton.styleFrom(
      backgroundColor: ChummePalette.black.withValues(alpha: 0.18),
      foregroundColor: context.chumme.colors.textPrimary,
    ),
    icon: Icon(icon),
  );
}

class _ArtworkOverlay extends StatelessWidget {
  const _ArtworkOverlay({required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onPressed != null,
    label: onPressed == null ? label : 'Retry loading track',
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onPressed,
      child: ColoredBox(
        color: ChummePalette.black.withValues(alpha: 0.25),
        child: Center(child: Text(label, style: Theme.of(context).textTheme.labelLarge)),
      ),
    ),
  );
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.isPlaying, required this.title, required this.onPressed});

  final bool isPlaying;
  final String title;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: isPlaying ? 'Pause $title' : 'Play $title',
    excludeSemantics: true,
    child: Material(
      color: ChummePalette.white,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox.square(
          dimension: 64,
          child: Icon(
            isPlaying ? PhosphorIconsFill.pause : PhosphorIconsFill.play,
            size: 30,
            color: ChummePalette.black,
          ),
        ),
      ),
    ),
  );
}

/// Own widget so the position ticking repaints the bar, not the screen.
class _PlayerSeekBar extends ConsumerWidget {
  const _PlayerSeekBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final position = ref.watch(playerProvider.select((s) => s.position));
    final duration = ref.watch(playerProvider.select((s) => s.duration));
    return SeekBar(
      position: position,
      duration: duration,
      onSeek: ref.read(playerProvider.notifier).seekTo,
    );
  }
}

class _UpNext extends ConsumerWidget {
  const _UpNext();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final queue = ref.watch(playerProvider.select((s) => s.queue));

    return Semantics(
      button: true,
      label: 'Up next. Opens the full playback queue',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => showQueueSheet(context),
        child: Container(
          padding: const EdgeInsets.only(top: ChummeSpace.s3),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: c.hairlineLight)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Up Next', style: t.labelLarge),
                  Text(
                    'Tap to open queue',
                    style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: ChummeType.bodySm),
                  ),
                ],
              ),
              for (final next in queue.take(2))
                Text(
                  '${next.title} • ${next.artistLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: ChummeType.bodySm),
                ),
              if (queue.isEmpty)
                Text(
                  'Queue is empty',
                  style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: ChummeType.bodySm),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
