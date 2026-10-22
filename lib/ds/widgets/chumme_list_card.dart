import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../chumme_theme.dart';
import '../tokens.dart';
import 'chumme_glass_surface.dart';
import 'chumme_pressable.dart';

/// Horizontal list row on glass: leading icon (usually a [ChummeIconTile]),
/// title + subtitle, trailing accessory. Port of RN
/// `modules/chumme-ds/components/ListCard.tsx`.
///
/// Additions over RN:
/// - A tappable row with no [trailing] gets a chevron, so it reads as
///   navigable. RN rows show nothing and look the same as static ones.
/// - On press the chevron nudges toward where the tap goes.
/// - A screen reader hears the whole row as one button with the title and
///   subtitle as its label, not three separate items.
class ChummeListCard extends StatelessWidget {
  const ChummeListCard({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    this.onPressed,
    this.onLongPress,
    this.longPressHint,
    this.holo = false,
  });

  final String title;
  final String? subtitle;
  final Widget? icon;

  /// Replaces the chevron on a tappable row (a [ChummeWaveform], a badge).
  final Widget? trailing;
  final VoidCallback? onPressed;

  /// See [ChummePressable.onLongPress].
  final VoidCallback? onLongPress;
  final String? longPressHint;
  final bool holo;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final accessory = trailing ?? (onPressed != null ? const _Chevron() : null);

    return ChummeGlassSurface(
      holo: holo,
      onPressed: onPressed,
      onLongPress: onLongPress,
      longPressHint: longPressHint,
      padding: const EdgeInsets.all(ChummeSpace.s4),
      child: Row(
        children: [
          if (icon != null) ...[icon!, const SizedBox(width: ChummeSpace.s4)],
          Expanded(
            child: Column(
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
              ],
            ),
          ),
          if (accessory != null) ...[const SizedBox(width: ChummeSpace.s4), accessory],
        ],
      ),
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron();

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final press = ChummePressable.pressOf(context);
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: press,
        builder: (context, child) =>
            Transform.translate(offset: Offset((rtl ? -3 : 3) * press.value, 0), child: child),
        child: Icon(
          rtl ? PhosphorIconsBold.caretLeft : PhosphorIconsBold.caretRight,
          size: 18,
          color: context.chumme.colors.textMuted,
        ),
      ),
    );
  }
}
