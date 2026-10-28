import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../ds/tokens.dart';
import '../providers/liked_songs.dart';
import '../providers/player_controller.dart';
import 'artwork.dart';
import 'track_options.dart';

/// What's playing, docked above the tab bar while you browse the library:
/// artwork, title, like / play / next, and a thin progress line. Tap it for the
/// full player. RN `MiniPlayerBar`.
///
/// Takes no space when nothing is loaded.
class MiniPlayerBar extends ConsumerWidget {
  const MiniPlayerBar({super.key});

  static const height = 56.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = ref.watch(playerProvider.select((s) => s.currentTrack));
    if (track == null) return const SizedBox.shrink();

    // The bar is dark wine in both themes, so its ink is fixed rather than
    // following textPrimary (near-black in light mode).
    const ink = ChummePalette.white;
    final t = Theme.of(context).textTheme;
    final player = ref.read(playerProvider.notifier);
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));
    final isLiked = ref.watch(likedIdsProvider.select((ids) => ids.contains(track.id)));

    Widget button(IconData icon, String label, VoidCallback onPressed, {Color? color}) =>
        IconButton(
          onPressed: onPressed,
          tooltip: label,
          iconSize: 22,
          visualDensity: VisualDensity.compact,
          color: color ?? ink,
          icon: Icon(icon),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s2, 0, ChummeSpace.s2, ChummeSpace.s2),
      child: Material(
        color: ChummePalette.wine800.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: height,
          child: Stack(
            children: [
              Semantics(
                button: true,
                label:
                    'Open player. ${track.title}${track.artistLabel.isEmpty ? '' : ' by ${track.artistLabel}'}',
                child: InkWell(
                  onTap: () => context.push(Routes.collabSongDetails),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s2),
                    child: Row(
                      spacing: 10,
                      children: [
                        Hero(
                          tag: nowPlayingArtworkTag,
                          child: Artwork(
                            imageUrl: track.coverUrl,
                            size: 40,
                            radius: 6,
                            fallbackKey: track.title,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.labelMedium?.copyWith(color: ink),
                              ),
                              Text(
                                track.artistLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.bodySmall?.copyWith(
                                  color: ink.withValues(alpha: 0.65),
                                  fontSize: ChummeType.caption,
                                ),
                              ),
                            ],
                          ),
                        ),
                        button(
                          isLiked ? PhosphorIconsFill.heart : PhosphorIconsRegular.heart,
                          isLiked ? 'Unlike song' : 'Like song',
                          () => toggleLike(context, ref, track),
                          color: isLiked ? ChummePalette.pink300 : null,
                        ),
                        button(
                          isPlaying ? PhosphorIconsFill.pause : PhosphorIconsFill.play,
                          isPlaying ? 'Pause' : 'Play',
                          player.togglePlay,
                        ),
                        button(PhosphorIconsFill.skipForward, 'Next track', player.playNext),
                      ],
                    ),
                  ),
                ),
              ),
              const Positioned(left: 8, right: 8, bottom: 0, child: _Progress(color: ink)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Split out so the once-a-moment position updates repaint a 3dp line, not the
/// whole bar.
class _Progress extends ConsumerWidget {
  const _Progress({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(playerProvider.select((s) => s.progress));
    return ExcludeSemantics(
      child: LinearProgressIndicator(
        value: progress,
        minHeight: 3,
        color: color,
        backgroundColor: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(1.5),
      ),
    );
  }
}
