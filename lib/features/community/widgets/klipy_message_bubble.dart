import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/klipy_item.dart';

/// A GIF or sticker in the chat. A GIF sits in a rounded frame, a sticker
/// floats with no background, like KakaoTalk emoticons.
///
/// Loaded straight from KLIPY's URL with [Image.network] (memory cache only):
/// KLIPY's rules forbid keeping copies of their media, so no disk cache.
class KlipyMessageBubble extends StatelessWidget {
  const KlipyMessageBubble({super.key, required this.item, this.onLongPress});

  final KlipyItem item;
  final VoidCallback? onLongPress;

  static const gifMaxWidth = 220.0;
  static const gifMaxHeight = 260.0;
  static const stickerSize = 140.0;

  /// Fits [item] in the box its kind allows, keeping its shape.
  Size get displaySize {
    final ratio = item.aspectRatio.clamp(0.4, 3.0);
    final isSticker = item.kind == KlipyKind.sticker;
    final maxW = isSticker ? stickerSize : gifMaxWidth;
    final maxH = isSticker ? stickerSize : gifMaxHeight;
    var w = maxW;
    var h = w / ratio;
    if (h > maxH) {
      h = maxH;
      w = h * ratio;
    }
    return Size(w, h);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final size = displaySize;
    final isSticker = item.kind == KlipyKind.sticker;
    final label = item.title.isEmpty ? item.kind.label : '${item.kind.label}: ${item.title}';

    final image = Image.network(
      item.url,
      width: size.width,
      height: size.height,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (frame != null || wasSynchronouslyLoaded) return child;
        return _Placeholder(size: size, showBackground: !isSticker);
      },
      errorBuilder: (context, error, stackTrace) => SizedBox.fromSize(
        size: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.surfaceCardHover,
            borderRadius: BorderRadius.circular(14),
          ),
          // Scaled down to fit: a wide sticker can be under 80px tall.
          child: Padding(
            padding: const EdgeInsets.all(ChummeSpace.s2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: ChummeSpace.s1,
                children: [
                  Icon(PhosphorIconsRegular.imageBroken, color: c.textMuted),
                  Text(
                    '${item.kind.label} unavailable',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.textMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Semantics(
      image: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: isSticker
            ? image
            : ClipRRect(borderRadius: BorderRadius.circular(14), child: image),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.size, required this.showBackground});

  final Size size;
  final bool showBackground;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return SizedBox.fromSize(
      size: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: showBackground ? c.surfaceCardHover : c.surfaceCardHover.withValues(alpha: 0),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Center(
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: c.textMuted),
          ),
        ),
      ),
    );
  }
}
