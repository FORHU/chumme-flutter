import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../chumme_theme.dart';
import '../tokens.dart';

/// Avatar sizes in use across the RN app. [ChummeAvatar.size] takes any
/// number; these keep screens from inventing near-duplicates.
abstract final class ChummeAvatarSize {
  static const double xs = 24;

  /// Participant stacks (RN RoomScreen).
  static const double sm = 36;

  /// RN Avatar default.
  static const double md = 44;
  static const double lg = 64;
  static const double xl = 96;

  /// Photocard frame (RN RoomScreen).
  static const double photocard = 130;
}

enum ChummeAvatarFrame {
  circle,

  /// The K-pop photocard: a tall die-cut card with a bias-coloured border.
  photocard,
}

/// Port of RN `modules/chumme-ds/components/Avatar.tsx`.
///
/// Initials always sit underneath. The photo fades in over them once it's
/// decoded, and if [src] is missing or fails to load the initials simply stay,
/// so there's never an empty circle or a broken-image icon. Initials come from
/// [initials], or from [name] ("Kim Jiwoo" → "KJ").
///
/// [ring] draws a brand (or [biasColor]) ring with a dark gap inside it, and
/// animates in when toggled. RN draws the ring over the photo's edge and
/// ignores [biasColor] on circles.
class ChummeAvatar extends StatelessWidget {
  const ChummeAvatar({
    super.key,
    this.src,
    this.name,
    this.initials,
    this.size = ChummeAvatarSize.md,
    this.ring = false,
    this.frame = ChummeAvatarFrame.circle,
    this.biasColor,
  });

  final String? src;

  /// Screen reader label, and the source of initials when [initials] is null.
  /// Without it the avatar is decorative.
  final String? name;
  final String? initials;
  final double size;
  final bool ring;
  final ChummeAvatarFrame frame;
  final Color? biasColor;

  static String initialsOf(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words.take(2).map((w) => w.characters.first.toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : ChummeMotion.state;
    final isCard = frame == ChummeAvatarFrame.photocard;
    final accent = biasColor ?? chumme.colors.brandPrimary;

    final face = _Face(
      src: src,
      initials: initials ?? (name == null ? '' : initialsOf(name!)),
      fontSize: size * 0.36,
      fadeDuration: duration,
      // The card is taller than wide; decode for the longer side so `cover`
      // never upscales.
      decodeExtent: isCard ? size * 1.3 : size,
    );

    final Widget avatar;
    if (isCard) {
      avatar = Container(
        width: size,
        height: size * 1.3,
        padding: EdgeInsets.all(size * 0.05),
        decoration: BoxDecoration(
          color: accent,
          borderRadius: BorderRadius.circular(size * 0.16),
          boxShadow: chumme.shadows.photocard,
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(size * 0.12), child: face),
      );
    } else {
      // Ring 3, gap 2 at 44, scaled with the avatar. The footprint never
      // changes, so toggling the ring doesn't shift the layout.
      final ringWidth = ring ? (size * 0.068).clamp(2.0, 4.0) : 0.0;
      final gap = ring ? (size * 0.045).clamp(1.5, 3.0) : 0.0;
      avatar = AnimatedContainer(
        duration: duration,
        curve: ChummeMotion.stateCurve,
        width: size,
        height: size,
        padding: EdgeInsets.all(ringWidth),
        decoration: ShapeDecoration(
          shape: const CircleBorder(),
          color: ring ? accent : accent.withValues(alpha: 0),
        ),
        child: AnimatedContainer(
          duration: duration,
          curve: ChummeMotion.stateCurve,
          padding: EdgeInsets.all(gap),
          decoration: ShapeDecoration(shape: const CircleBorder(), color: chumme.colors.bgApp),
          child: ClipOval(child: face),
        ),
      );
    }

    if (name == null) return ExcludeSemantics(child: avatar);
    return Semantics(image: true, label: name, excludeSemantics: true, child: avatar);
  }
}

/// Initials on the brand ground, with the photo fading in on top.
class _Face extends StatelessWidget {
  const _Face({
    required this.src,
    required this.initials,
    required this.fontSize,
    required this.fadeDuration,
    required this.decodeExtent,
  });

  final String? src;
  final String initials;
  final double fontSize;
  final Duration fadeDuration;
  final double decodeExtent;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final url = src;

    return ColoredBox(
      color: chumme.fills.brandIcon,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: Text(
              initials,
              maxLines: 1,
              // Initials are sized to the avatar, not the reader's text scale;
              // scaling them would just overflow the circle.
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: ChummeType.bold,
                color: chumme.colors.textOnBrand,
                height: 1,
              ),
            ),
          ),
          if (url != null && url.isNotEmpty)
            Image(
              // Decode at display size, not the upload's: a list of 36dp
              // avatars shouldn't hold full-size photos in memory. Width only,
              // so the aspect ratio is kept.
              image: ResizeImage.resizeIfNeeded(
                (decodeExtent * MediaQuery.devicePixelRatioOf(context)).round(),
                null,
                CachedNetworkImageProvider(url),
              ),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                // Already cached: show it straight away rather than fading in
                // something the user has seen before.
                if (wasSynchronouslyLoaded) return child;
                return AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: fadeDuration,
                  curve: ChummeMotion.stateCurve,
                  child: child,
                );
              },
              // The initials underneath are the fallback.
              errorBuilder: (context, error, stack) => const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }
}
