import 'package:flutter/material.dart';

import '../chumme_theme.dart';
import '../tokens.dart';
import 'chumme_glass_surface.dart';
import 'chumme_pressable.dart';

/// Vertical feature tile on glass: icon at the top, title + subtitle pinned to
/// the bottom, optional footer. Port of RN
/// `modules/chumme-ds/components/FeatureCard.tsx`.
///
/// Additions over RN:
/// - On press the icon lifts slightly off the card while the card itself
///   dips, so the tap feels like it lands on the tile.
/// - Side by side, give both cards the same height by wrapping the row in
///   [IntrinsicHeight] with each card in [Expanded]; the text stays pinned to
///   the bottom of the taller one. RN cards in a row size independently.
///
/// ```dart
/// IntrinsicHeight(
///   child: Row(
///     crossAxisAlignment: CrossAxisAlignment.stretch,
///     children: [
///       Expanded(child: ChummeFeatureCard(...)),
///       const SizedBox(width: ChummeSpace.s3),
///       Expanded(child: ChummeFeatureCard(...)),
///     ],
///   ),
/// )
/// ```
class ChummeFeatureCard extends StatelessWidget {
  const ChummeFeatureCard({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.footer,
    this.onPressed,
    this.holo = false,
  });

  final String title;
  final String? subtitle;
  final Widget? icon;
  final Widget? footer;
  final VoidCallback? onPressed;
  final bool holo;

  /// RN `minHeight: 160`, padding included.
  static const double minHeight = 160;
  static const double _padding = ChummeSpace.s5;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    return ChummeGlassSurface(
      holo: holo,
      onPressed: onPressed,
      padding: const EdgeInsets.all(_padding),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: minHeight - _padding * 2),
        // min + spaceBetween: hugs the content when there's room to spare,
        // pins the text to the bottom when the card is taller (minHeight, or a
        // stretched row). No Spacer, so it's safe in a scroll view.
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null)
              Padding(
                padding: const EdgeInsets.only(bottom: ChummeSpace.s3),
                child: _Lift(child: icon!),
              ),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleMedium!.copyWith(color: c.textPrimary),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodyLarge!.copyWith(color: c.textSecondary),
                  ),
                ],
                if (footer != null) ...[const SizedBox(height: ChummeSpace.s3), footer!],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Raises its child 2dp and grows it 4% as the card is pressed.
class _Lift extends StatelessWidget {
  const _Lift({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final press = ChummePressable.pressOf(context);
    return AnimatedBuilder(
      animation: press,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, -2 * press.value),
        child: Transform.scale(
          scale: 1 + 0.04 * press.value,
          alignment: Alignment.bottomCenter,
          child: child,
        ),
      ),
      child: child,
    );
  }
}
