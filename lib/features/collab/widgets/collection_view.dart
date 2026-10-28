import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/music_models.dart';
import '../providers/player_controller.dart';
import 'artwork.dart';
import 'equalizer_bars.dart';
import 'mini_player_bar.dart';
import 'track_options.dart';

/// What a collection's detail screens share: a playlist, Liked Songs, an
/// artist, an album. Cover, name, play / shuffle, then the songs.
/// RN `CollectionHeader` + `CollectionActions` + `CollectionTrackRow` + the
/// hero in `PlaylistDetailView`.
///
/// Docks the mini player under the list, like the library does.
class CollectionView extends ConsumerWidget {
  const CollectionView({
    super.key,
    required this.title,
    required this.tracks,
    required this.meta,
    this.description = '',
    this.artworkUrl,
    this.collectionId,
    this.headerActions = const [],
    this.onOptions,
    this.optionsLabel = 'Options',
    this.isLiked,
    this.onToggleLike,
    this.onRefresh,
    this.onReorder,
    this.onRemoveTrack,
    this.footer,
    this.emptyLabel = 'No songs yet',
  });

  final String title;
  final String description;
  final String meta;
  final String? artworkUrl;
  final List<Track> tracks;

  /// Names the collection to the player ("Playing from…").
  final String? collectionId;

  /// Buttons at the right of the header.
  final List<Widget> headerActions;

  /// The ⋯ beside the heart.
  final VoidCallback? onOptions;
  final String optionsLabel;

  /// Show a heart that follows [isLiked]; null leaves it out.
  final bool? isLiked;
  final VoidCallback? onToggleLike;

  final Future<void> Function()? onRefresh;

  /// Adds a drag handle to every row. [ReorderableListView.onReorderItem].
  final void Function(int oldIndex, int newIndex)? onReorder;

  /// Adds "Remove from playlist" to a song's ⋯ menu.
  final void Function(Track track)? onRemoveTrack;
  final Widget? footer;
  final String emptyLabel;

  void _play(WidgetRef ref, {required bool shuffle}) {
    if (tracks.isEmpty) return;
    final player = ref.read(playerProvider.notifier);
    final list = [...tracks];
    if (shuffle) {
      list.shuffle(ref.read(playerRandomProvider));
      if (!ref.read(playerProvider).isShuffled) player.toggleShuffle();
    }
    player.setTrack(list.first, queue: list, playlistId: collectionId, playlistName: title);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final currentId = ref.watch(playerProvider.select((s) => s.currentTrack?.id));
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));
    final reorderable = onReorder != null;
    // A song and which time it appears, so a row keeps its id when rows
    // above it go (an index wouldn't).
    final seen = <String, int>{};
    final rowIds = [
      for (final track in tracks) '${track.id}#${seen[track.id] = (seen[track.id] ?? -1) + 1}',
    ];

    Widget row(int i) {
      final track = tracks[i];
      final remove = onRemoveTrack;
      return ChummeAppear(
        key: ValueKey(rowIds[i]),
        id: rowIds[i],
        // [self] is inside the row, so Remove can play it out first.
        child: Builder(
          builder: (self) => _TrackRow(
            track: track,
            index: i,
            isCurrent: currentId == track.id,
            animate: isPlaying,
            onPressed: () => ref
                .read(playerProvider.notifier)
                .setTrack(track, queue: tracks, playlistId: collectionId, playlistName: title),
            onOptions: () => showTrackOptions(
              context,
              ref,
              track,
              queue: tracks,
              playlistId: collectionId,
              playlistName: title,
              onRemoveFromPlaylist: remove == null
                  ? null
                  : (track) async {
                      await ChummeAppear.leave(self);
                      remove(track);
                    },
            ),
            trailing: reorderable
                ? ReorderableDragStartListener(
                    index: i,
                    child: Semantics(
                      label: 'Reorder ${track.title}',
                      hint: 'Press and hold, then drag to move this track',
                      child: Padding(
                        padding: const EdgeInsets.all(ChummeSpace.s2),
                        child: Icon(PhosphorIconsBold.dotsSixVertical, size: 20, color: c.fog700),
                      ),
                    ),
                  )
                : null,
          ),
        ),
      );
    }

    final body = ChummeListMotion(
      ids: rowIds,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
            sliver: SliverList.list(
              children: [
                const SizedBox(height: ChummeSpace.s2),
                Center(
                  child: LayoutBuilder(
                    builder: (context, box) => Artwork(
                      imageUrl: artworkUrl,
                      size: box.maxWidth.clamp(0, 220),
                      radius: 14,
                      fallbackKey: title,
                    ),
                  ),
                ),
                const SizedBox(height: ChummeSpace.s4),
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.headlineMedium),
                if (description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: ChummeSpace.s1),
                    child: Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall?.copyWith(color: c.textMuted),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(meta, style: t.bodySmall?.copyWith(color: c.textMuted)),
                ),
                const SizedBox(height: ChummeSpace.s4),
                _Actions(
                  name: title,
                  isLiked: isLiked,
                  onToggleLike: onToggleLike,
                  onOptions: onOptions,
                  optionsLabel: optionsLabel,
                  empty: tracks.isEmpty,
                  onPlay: () => _play(ref, shuffle: false),
                  onShuffle: () => _play(ref, shuffle: true),
                ),
                const SizedBox(height: ChummeSpace.s4),
              ],
            ),
          ),
          if (tracks.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: ChummeSpace.s6),
                child: Center(
                  child: Text(emptyLabel, style: t.bodyMedium?.copyWith(color: c.textMuted)),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
              sliver: reorderable
                  ? SliverReorderableList(
                      itemCount: tracks.length,
                      onReorderItem: onReorder!,
                      itemBuilder: (_, i) => row(i),
                    )
                  : SliverList.builder(itemCount: tracks.length, itemBuilder: (_, i) => row(i)),
            ),
          if (footer != null)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(ChummeSpace.s4, ChummeSpace.s2, ChummeSpace.s4, 0),
              sliver: SliverToBoxAdapter(child: footer),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: ChummeSpace.s5)),
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: ChummeSpace.s4,
                vertical: ChummeSpace.s2,
              ),
              child: Row(
                spacing: ChummeSpace.s2,
                children: [
                  BackHeaderButton(onPressed: () => context.pop()),
                  const Spacer(),
                  ...headerActions,
                ],
              ),
            ),
            Expanded(
              child: onRefresh == null
                  ? body
                  : RefreshIndicator(color: c.brandPrimary, onRefresh: onRefresh!, child: body),
            ),
            const MiniPlayerBar(),
          ],
        ),
      ),
    );
  }
}

/// The round back button used on collection headers.
class BackHeaderButton extends StatelessWidget {
  const BackHeaderButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) =>
      HeaderButton(icon: PhosphorIconsBold.caretLeft, label: 'Go back', onPressed: onPressed);
}

/// A 40dp round button on a dark wash, for collection headers.
class HeaderButton extends StatelessWidget {
  const HeaderButton({super.key, required this.icon, required this.label, required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: label,
    onPressed: onPressed,
    iconSize: 22,
    style: IconButton.styleFrom(
      fixedSize: const Size.square(40),
      backgroundColor: ChummePalette.black.withValues(alpha: 0.18),
      foregroundColor: context.chumme.colors.textPrimary,
    ),
    icon: Icon(icon),
  );
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.name,
    required this.isLiked,
    required this.onToggleLike,
    required this.onOptions,
    required this.optionsLabel,
    required this.empty,
    required this.onPlay,
    required this.onShuffle,
  });

  final String name;
  final bool? isLiked;
  final VoidCallback? onToggleLike;
  final VoidCallback? onOptions;
  final String optionsLabel;
  final bool empty;
  final VoidCallback onPlay;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    Widget pinkCircle({
      required Widget child,
      required String label,
      required VoidCallback onTap,
    }) => Semantics(
      button: true,
      enabled: !empty,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: empty ? c.brandPrimary.withValues(alpha: ChummeOpacity.disabled) : c.brandPrimary,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: empty ? null : onTap,
          child: SizedBox.square(dimension: 56, child: Center(child: child)),
        ),
      ),
    );

    return Row(
      spacing: 10,
      children: [
        if (isLiked != null)
          HeaderButton(
            icon: isLiked! ? PhosphorIconsFill.heart : PhosphorIconsRegular.heart,
            label: isLiked! ? 'Unlike $name' : 'Like $name',
            onPressed: onToggleLike,
          ),
        if (onOptions != null)
          HeaderButton(
            icon: PhosphorIconsBold.dotsThree,
            label: optionsLabel,
            onPressed: onOptions,
          ),
        const Spacer(),
        pinkCircle(
          label: 'Play $name',
          onTap: onPlay,
          child: Text('Play', style: t.labelMedium?.copyWith(color: ChummePalette.black)),
        ),
        pinkCircle(
          label: 'Shuffle play $name',
          onTap: onShuffle,
          child: const Icon(PhosphorIconsBold.shuffle, size: 22, color: ChummePalette.black),
        ),
      ],
    );
  }
}

class _TrackRow extends StatelessWidget {
  const _TrackRow({
    required this.track,
    required this.index,
    required this.isCurrent,
    required this.animate,
    required this.onPressed,
    required this.onOptions,
    this.trailing,
  });

  final Track track;
  final int index;
  final bool isCurrent;
  final bool animate;
  final VoidCallback onPressed;
  final VoidCallback onOptions;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: isCurrent,
      label:
          '${isCurrent ? 'Now playing. ' : ''}Play ${track.title}'
          '${track.artistLabel.isEmpty ? '' : ' by ${track.artistLabel}'}',
      hint: 'Double tap and hold for track options',
      onLongPress: onOptions,
      excludeSemantics: true,
      child: Material(
        color: isCurrent ? c.textPrimary.withValues(alpha: 0.06) : ChummePalette.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          onLongPress: onOptions,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Row(
              spacing: 10,
              children: [
                SizedBox(
                  width: 26,
                  child: Center(
                    child: isCurrent
                        ? EqualizerBars(animate: animate)
                        : Text('${index + 1}', style: t.labelMedium?.copyWith(color: c.textMuted)),
                  ),
                ),
                Artwork(imageUrl: track.coverUrl, size: 40, radius: 8, fallbackKey: track.title),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.labelLarge?.copyWith(fontSize: ChummeType.body),
                      ),
                      Text(
                        track.artistLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall?.copyWith(
                          color: c.textMuted,
                          fontSize: ChummeType.bodySm,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'More options for ${track.title}',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  color: c.textMuted,
                  onPressed: onOptions,
                  icon: const Icon(PhosphorIconsBold.dotsThree),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
