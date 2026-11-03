import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/music_models.dart';
import '../providers/library_providers.dart';
import 'artwork.dart';
import 'library_widgets.dart';

/// Your playlists as cards with their covers, New playlist first so it's
/// always in reach. Profile and the Collab library both show them this way.
///
/// As a shelf the cards run sideways, sized so the last one on screen shows
/// 30%, which says there's more to swipe to. With [wrap] they fill rows down
/// the page instead, for a page that's only playlists.
///
/// Before the playlists first load only New playlist (and Liked Songs) shows,
/// which already sets the shelf's height; a failed load adds a card that
/// retries on tap. A refresh keeps the old cards up until the new ones arrive.
class PlaylistShelf extends ConsumerWidget {
  const PlaylistShelf({
    super.key,
    required this.onNew,
    required this.onOpen,
    this.onOptions,
    this.onLiked,
    this.likedCount = 0,
    this.retryCard = true,
    this.wrap = false,
  });

  final VoidCallback onNew;
  final ValueChanged<Playlist> onOpen;

  /// What a long press on a playlist's card does.
  final ValueChanged<Playlist>? onOptions;

  /// Adds a Liked Songs card after New playlist, which opens with this.
  final VoidCallback? onLiked;
  final int likedCount;

  /// Off where a banner above already says the load failed and offers a retry.
  final bool retryCard;

  final bool wrap;

  static const _gap = ChummeSpace.s3;
  static const _gutter = ChummeSpace.s4;

  /// How much of the card at the screen edge shows.
  static const _peek = 0.3;

  /// Roughly how wide a card wants to be; wider screens fit more of them.
  static const _idealWidth = 150.0;

  /// Width for a card so [_peek] of one is left at the trailing edge, with
  /// at least two whole cards before it.
  static double cardWidth(double viewport) {
    final room = viewport - _gutter;
    final whole = ((room - _peek * _idealWidth) / (_idealWidth + _gap)).floor().clamp(2, 8);
    return (room - whole * _gap) / (whole + _peek);
  }

  /// Width for a card so whole ones fill each row between the gutters.
  static double wrapWidth(double viewport) {
    final room = viewport - 2 * _gutter;
    final columns = ((room + _gap) / (_idealWidth + _gap)).floor().clamp(2, 8);
    return (room - (columns - 1) * _gap) / columns;
  }

  static String _songs(int n) => n == 1 ? '1 song' : '$n songs';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(playlistsProvider);
    final chumme = context.chumme;
    final c = chumme.colors;
    final error = Theme.of(context).colorScheme.error;
    final options = onOptions;

    return LayoutBuilder(
      builder: (context, box) {
        final width = wrap ? wrapWidth(box.maxWidth) : cardWidth(box.maxWidth);

        /// A square face for the cards that aren't playlists: an icon on a
        /// faint outline, or on [fill].
        Widget iconFace(IconData icon, Color color, {Color? fill}) => SizedBox.square(
          dimension: width,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(ChummeRadius.sm),
              border: fill == null ? Border.all(color: c.borderStrong) : null,
            ),
            child: Center(child: Icon(icon, size: 32, color: color)),
          ),
        );

        final cards = [
          ShelfCard(
            width: width,
            title: 'New playlist',
            subtitle: ' ',
            semanticLabel: 'New playlist',
            onPressed: onNew,
            cover: iconFace(PhosphorIconsRegular.plus, c.brandPrimary),
          ),
          if (onLiked case final open?)
            ShelfCard(
              width: width,
              title: 'Liked Songs',
              subtitle: _songs(likedCount),
              semanticLabel: 'Liked Songs, ${_songs(likedCount)}',
              onPressed: open,
              cover: iconFace(PhosphorIconsFill.heart, c.textOnBrand, fill: chumme.fills.brandBtn),
            ),
          if (playlists.value case final items?)
            for (final p in items)
              ShelfCard(
                width: width,
                title: p.name,
                subtitle: _songs(p.trackCount),
                semanticLabel: '${p.name}, ${_songs(p.trackCount)}',
                onPressed: () => onOpen(p),
                onLongPress: options == null ? null : () => options(p),
                cover: Artwork(
                  imageUrl: p.artworkUrl,
                  size: width,
                  radius: ChummeRadius.sm,
                  fallbackKey: p.id,
                ),
              )
          else if (playlists.hasError && retryCard)
            ShelfCard(
              width: width,
              title: 'Couldn’t load',
              subtitle: 'Tap to retry',
              semanticLabel: 'Couldn’t load your playlists. Retry',
              onPressed: () => ref.invalidate(playlistsProvider),
              cover: iconFace(PhosphorIconsRegular.arrowClockwise, error),
            ),
        ];

        if (wrap) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: _gutter),
            child: Wrap(spacing: _gap, runSpacing: ChummeSpace.s4, children: cards),
          );
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: _gutter),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: _gap, children: cards),
        );
      },
    );
  }
}
