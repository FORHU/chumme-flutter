import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../chumme_theme.dart';
import '../tokens.dart';
import 'chumme_glass_surface.dart';

/// A section of [ChummeListRow]s on one glass surface, split by hairlines.
/// The quiet alternative to a stack of [ChummeListCard]s: one surface per
/// section instead of one per row, so a long settings-style page reads as a
/// few blocks and the content, not the chrome, draws the eye.
class ChummeListGroup extends StatelessWidget {
  const ChummeListGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final divider = Divider(
      height: 1,
      thickness: 1,
      // Lines up with the row text, past the icon, as grouped lists do.
      indent: ChummeListRow.textInset,
      color: context.chumme.colors.borderSubtle,
    );
    return ChummeGlassSurface(
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, child) in children.indexed) ...[if (i > 0) divider, child],
          ],
        ),
      ),
    );
  }
}

/// One row of a [ChummeListGroup]: outline icon, title, an optional value on
/// the trailing side (a count, a setting), and a chevron when it opens
/// something (not on [accent] rows, which act in place). 56dp tall at least, so the whole row is an easy target.
///
/// [leading] replaces the icon for content with its own picture (cover art).
/// [accent] tints the icon and title, for the one call to action in a group
/// (brand) or a destructive one (error); everything else stays neutral.
class ChummeListRow extends StatelessWidget {
  const ChummeListRow({
    super.key,
    required this.title,
    this.icon,
    this.leading,
    this.value,
    this.accent,
    this.onPressed,
  }) : assert(icon == null || leading == null, 'Pass an icon or a leading widget, not both');

  final String title;
  final IconData? icon;
  final Widget? leading;
  final String? value;
  final Color? accent;
  final VoidCallback? onPressed;

  /// Where the title starts, and so where the dividers between rows start.
  static const textInset = ChummeSpace.s4 + _leadingSize + ChummeSpace.s3;
  static const _leadingSize = 36.0;
  static const _valueMaxShare = 0.4;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final lead =
        leading ?? (icon == null ? null : Icon(icon, size: 22, color: accent ?? c.textSecondary));

    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4, vertical: 10),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              SizedBox.square(
                dimension: _leadingSize,
                child: lead == null ? null : Center(child: ExcludeSemantics(child: lead)),
              ),
              const SizedBox(width: ChummeSpace.s3),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodyLarge!.copyWith(color: accent ?? c.textPrimary),
                ),
              ),
              if (value != null && value!.isNotEmpty) ...[
                const SizedBox(width: ChummeSpace.s3),
                // Its own width, so the title gets the rest; capped so large text
                // or a long value can't push the row past its edge.
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: constraints.maxWidth * _valueMaxShare),
                  child: Text(
                    value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodyMedium!.copyWith(color: c.textMuted),
                  ),
                ),
              ],
              if (onPressed != null && accent == null) ...[
                const SizedBox(width: ChummeSpace.s2),
                ExcludeSemantics(
                  child: Icon(
                    rtl ? PhosphorIconsRegular.caretLeft : PhosphorIconsRegular.caretRight,
                    size: 16,
                    color: c.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (onPressed == null) return MergeSemantics(child: row);
    // One button for a screen reader: "Liked Songs, 12".
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(onTap: onPressed, child: row),
      ),
    );
  }
}
