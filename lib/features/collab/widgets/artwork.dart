import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';

/// The [Hero] tag on the playing song's cover in the mini player and the full
/// player, so opening the player flies the cover up into place.
const nowPlayingArtworkTag = 'now-playing-artwork';

/// Cover art, square. Without an image (or when it fails to load) a tinted tile
/// with a note stands in, the tint picked from [fallbackKey] so a given song
/// keeps its colour. RN `ArtworkSquare` / `AlbumArt`.
class Artwork extends StatelessWidget {
  const Artwork({
    super.key,
    required this.imageUrl,
    required this.size,
    this.radius = 8,
    this.fallbackKey = '',
    this.icon = PhosphorIconsFill.musicNotes,
  });

  final String? imageUrl;
  final double size;
  final double radius;
  final String fallbackKey;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final seed = (imageUrl ?? fallbackKey).codeUnits.fold(0, (a, b) => a + b);

    final fallback = ColoredBox(
      color: ChummePalette.artworkTints[seed % ChummePalette.artworkTints.length],
      child: Center(
        child: Icon(icon, size: (size * 0.28).clamp(18, 48), color: c.textMuted),
      ),
    );

    final url = imageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: url == null || url.isEmpty
            ? fallback
            : Image(
                // Cover art is shown at a handful of sizes; decode at the one
                // asked for, not the file's.
                image: ResizeImage.resizeIfNeeded(
                  (size * MediaQuery.devicePixelRatioOf(context)).round(),
                  null,
                  CachedNetworkImageProvider(url),
                ),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
                frameBuilder: (_, child, frame, sync) =>
                    sync || frame != null ? child : ColoredBox(color: c.surfaceCard),
              ),
      ),
    );
  }
}

/// An artist's photo, round.
class ArtworkCircle extends StatelessWidget {
  const ArtworkCircle({
    super.key,
    required this.imageUrl,
    required this.size,
    this.fallbackKey = '',
  });

  final String? imageUrl;
  final double size;
  final String fallbackKey;

  @override
  Widget build(BuildContext context) => ClipOval(
    child: Artwork(
      imageUrl: imageUrl,
      size: size,
      radius: 0,
      fallbackKey: fallbackKey,
      icon: PhosphorIconsFill.user,
    ),
  );
}
