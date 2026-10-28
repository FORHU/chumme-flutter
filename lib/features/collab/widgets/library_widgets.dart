import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/api/api_exception.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/music_models.dart';
import 'artwork.dart';

/// "Songs", "Artists"… above a shelf, with something optional on the right
/// (the sort button).
class SectionTitleRow extends StatelessWidget {
  const SectionTitleRow({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(ChummeSpace.s4, ChummeSpace.s4, ChummeSpace.s4, 10),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
        ?trailing,
      ],
    ),
  );
}

/// A song in a list: cover, title, artist, length, and ⋯. RN `SongRow`.
class SongRow extends StatelessWidget {
  const SongRow({super.key, required this.track, required this.onPressed, this.onOptions});

  final Track track;
  final VoidCallback onPressed;
  final VoidCallback? onOptions;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: 'Play ${track.title}',
      onLongPress: onOptions,
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        onLongPress: onOptions,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            spacing: 10,
            children: [
              Artwork(imageUrl: track.coverUrl, size: 48, radius: 6, fallbackKey: track.title),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      track.artistLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodyMedium?.copyWith(color: c.textMuted),
                    ),
                  ],
                ),
              ),
              Text(
                formatSeconds(track.durationSeconds),
                style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: ChummeType.bodySm),
              ),
              if (onOptions != null)
                IconButton(
                  tooltip: 'More options for ${track.title}',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  color: c.textMuted,
                  onPressed: onOptions,
                  icon: const Icon(PhosphorIconsBold.dotsThree),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A playlist (or Liked Songs) in a list. RN `PlaylistRowItem`.
class PlaylistRow extends StatelessWidget {
  const PlaylistRow({
    super.key,
    required this.title,
    required this.meta,
    required this.onPressed,
    this.imageUrl,
    this.isLiked = false,
    this.onOptions,
  });

  final String title;
  final String meta;
  final String? imageUrl;

  /// The Liked Songs row: a heart on the brand colour instead of artwork.
  final bool isLiked;
  final VoidCallback onPressed;
  final VoidCallback? onOptions;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: title,
      hint: 'Open playlist',
      onLongPress: onOptions,
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        onLongPress: onOptions,
        borderRadius: BorderRadius.circular(10),
        child: Row(
          spacing: 12,
          children: [
            if (isLiked)
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: chumme.fills.brandBtn,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(PhosphorIconsFill.heart, size: 18, color: c.textOnBrand),
              )
            else
              Artwork(imageUrl: imageUrl, size: 64, radius: 10, fallbackKey: title),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: ChummeType.bodySm),
                  ),
                ],
              ),
            ),
            if (onOptions != null)
              IconButton(
                tooltip: 'Playlist options',
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                color: c.textMuted,
                onPressed: onOptions,
                icon: const Icon(PhosphorIconsBold.dotsThree),
              ),
          ],
        ),
      ),
    );
  }
}

/// A square card: cover with a title and subtitle under it. Recently played,
/// albums.
class ShelfCard extends StatelessWidget {
  const ShelfCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onPressed,
    required this.semanticLabel,
    required this.cover,
    this.width = 140,
  });

  final String title;
  final String subtitle;
  final VoidCallback onPressed;
  final String semanticLabel;
  final Widget cover;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cover,
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.labelLarge?.copyWith(fontSize: ChummeType.body),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: ChummeType.bodySm),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Artist or album cards while the library loads, in the two-column grid they
/// stand in for. [round] for artists: a circle, lines centred under it.
class ShelfGridSkeleton extends StatelessWidget {
  const ShelfGridSkeleton({
    super.key,
    required this.label,
    required this.size,
    required this.aspectRatio,
    this.round = false,
  });

  final String label;
  final double size;
  final double aspectRatio;
  final bool round;

  @override
  Widget build(BuildContext context) => ChummeSkeleton(
    label: label,
    child: GridView.count(
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      childAspectRatio: aspectRatio,
      padding: const EdgeInsets.all(ChummeSpace.s4),
      children: [
        for (var i = 0; i < 6; i++)
          Center(
            child: SizedBox(
              width: size,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: round ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                children: [
                  ChummeSkeletonBar(width: size, height: size, radius: round ? size / 2 : 10),
                  const SizedBox(height: 10),
                  ChummeSkeletonBar(width: size * 0.7, height: 14),
                  const SizedBox(height: 4),
                  ChummeSkeletonBar(width: size * 0.4, height: 11),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

/// A horizontal shelf of [ShelfCard]s.
class Shelf extends StatelessWidget {
  const Shelf({super.key, required this.height, required this.children});

  final double height;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
      itemCount: children.length,
      separatorBuilder: (_, _) => const SizedBox(width: ChummeSpace.s3),
      itemBuilder: (_, i) => children[i],
    ),
  );
}

/// Pills under the header that switch what the library shows.
class LibraryTabBar<T> extends StatelessWidget {
  const LibraryTabBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });

  final List<(T, String)> tabs;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final t = Theme.of(context).textTheme;
    final light = Theme.brightnessOf(context) == Brightness.light;
    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
        itemCount: tabs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final (value, label) = tabs[i];
          final active = value == selected;
          return Center(
            child: Semantics(
              button: true,
              selected: active,
              label: 'Tab $label',
              excludeSemantics: true,
              child: Material(
                // The dark grey chip would be a black pill on a light page;
                // there an idle chip is a white one with an outline.
                color: active
                    ? chumme.colors.brandPrimary
                    : light
                    ? chumme.colors.surfaceCard
                    : ChummePalette.grey870,
                shape: StadiumBorder(
                  side: light && !active
                      ? BorderSide(color: chumme.colors.borderStrong)
                      : BorderSide.none,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onSelected(value),
                  child: Container(
                    height: 36,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      label,
                      style: t.labelMedium?.copyWith(
                        // White on the brand fill in either mode (textPrimary is
                        // ink in light mode).
                        color: active ? chumme.colors.textOnBrand : chumme.colors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Said above a list when a load failed, so an error doesn't look like an
/// empty library.
class LoadErrorBanner extends StatelessWidget {
  const LoadErrorBanner({
    super.key,
    required this.error,
    required this.onRetry,
    this.fallback = 'Could not load your library.',
  });

  final Object error;
  final VoidCallback onRetry;

  /// Said when [error] carries no message of its own.
  final String fallback;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(
        ChummeSpace.s4,
        ChummeSpace.s2,
        ChummeSpace.s4,
        ChummeSpace.s1,
      ),
      padding: const EdgeInsets.fromLTRB(
        ChummeSpace.s3,
        ChummeSpace.s1,
        ChummeSpace.s1,
        ChummeSpace.s1,
      ),
      decoration: BoxDecoration(
        color: ChummePalette.coral400.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(ChummeRadius.sm),
        border: Border.all(color: ChummePalette.coral400.withValues(alpha: 0.35)),
      ),
      child: Row(
        spacing: ChummeSpace.s2,
        children: [
          const Icon(PhosphorIconsFill.warningCircle, size: 18, color: ChummePalette.coral400),
          Expanded(
            child: Text(
              error is ApiException ? (error as ApiException).message : fallback,
              style: t.bodySmall?.copyWith(color: c.textPrimary),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
