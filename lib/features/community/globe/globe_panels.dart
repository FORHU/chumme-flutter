import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/tokens.dart';
import '../widgets/circle_row.dart' show CircleArt, formatMembers;
import 'community_geo.dart';
import 'hud_text.dart';

/// The globe's bottom-right corner panels and the pieces they share (RN
/// `callout-panel/*`): the "in view" list while nothing is open, and the
/// Circle detail / "circles here" panels in `circle_panels.dart`.

const double panelMaxW = 300;
const double panelMaxH = 340;
const double inViewW = 220;
const double inViewMinW = 180;

/// Rows shown before "+N more"; the list scrolls past ~4.
const int inViewMax = 20;
const double _inViewListMaxH = 180;

/// Every panel row is this tall, so "which row is at the top" is arithmetic.
const double panelRowH = 44;

const _enter = Duration(milliseconds: 260);

/// Glass card with a hairline in [accent] (RN `styles.panel`).
class PanelFrame extends StatelessWidget {
  const PanelFrame({
    super.key,
    required this.accent,
    required this.child,
    this.width,
    this.radius = 10,
  });

  final Color accent;
  final double? width;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    constraints: const BoxConstraints(maxHeight: panelMaxH),
    decoration: BoxDecoration(
      color: ChummeColors.glassSurfaceStrong,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: accent.withValues(alpha: 0.35)),
      boxShadow: const [
        BoxShadow(color: ChummePalette.shadow40, blurRadius: 16, offset: Offset(0, 6)),
      ],
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );
}

/// The small coloured dot that leads every panel title.
class PanelDot extends StatelessWidget {
  const PanelDot(this.color, {super.key});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 7,
    height: 7,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// Dot, upper-case title, and the panel's own buttons.
class PanelTitleRow extends StatelessWidget {
  const PanelTitleRow({
    super.key,
    required this.color,
    required this.title,
    this.actions = const [],
  });

  final Color color;
  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
    child: Row(
      children: [
        PanelDot(color),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: HudText.bold(11, ChummeColors.textPrimary),
          ),
        ),
        ...actions,
      ],
    ),
  );
}

/// A small square icon button for panel headers (RN `IconButton`).
class PanelIconButton extends StatelessWidget {
  const PanelIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    visualDensity: VisualDensity.compact,
    iconSize: 14,
    onPressed: onPressed,
    icon: Icon(icon, color: ChummeColors.textSecondary),
  );
}

/// One Circle or room in a panel list (RN `CalloutRow`): art, name, member
/// count, chevron. [highlighted] adds a tint and a bar in [color], so colour
/// isn't the only signal.
class PanelRow extends StatelessWidget {
  const PanelRow({
    super.key,
    required this.color,
    required this.imageUrl,
    required this.emoji,
    required this.name,
    required this.membersCount,
    required this.onTap,
    this.semanticNote = '',
    this.highlighted = false,
    this.onLongPress,
    this.trailing,
  });

  final Color color;
  final String? imageUrl;
  final String emoji;
  final String name;
  final int membersCount;
  final VoidCallback onTap;

  /// Extra words for screen readers, e.g. " Marked on the map."
  final String semanticNote;
  final bool highlighted;
  final VoidCallback? onLongPress;

  /// Replaces the chevron (a LIVE badge on a room).
  final Widget? trailing;

  factory PanelRow.circle(
    CommunityPoint point, {
    Key? key,
    required VoidCallback onTap,
    bool highlighted = false,
    String semanticNote = '',
    VoidCallback? onLongPress,
  }) => PanelRow(
    key: key,
    color: point.color,
    imageUrl: point.category.imageUrl,
    emoji: point.category.emojiIcon ?? '🌍',
    name: point.category.name,
    membersCount: point.category.membersCount,
    onTap: onTap,
    highlighted: highlighted,
    semanticNote: semanticNote,
    onLongPress: onLongPress,
  );

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: highlighted,
    label: '$name, ${formatMembers(membersCount)}.$semanticNote',
    onLongPressHint: onLongPress == null ? null : 'Delete',
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        height: panelRowH,
        decoration: BoxDecoration(
          color: highlighted ? color.withValues(alpha: 0.14) : null,
          borderRadius: BorderRadius.circular(4),
        ),
        padding: EdgeInsets.symmetric(horizontal: highlighted ? 6 : 0),
        child: Row(
          children: [
            if (highlighted) ...[
              Container(
                width: 2,
                height: 26,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(1)),
              ),
              const SizedBox(width: 6),
            ],
            CircleArt(imageUrl: imageUrl, emoji: emoji, color: color, size: 26),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: HudText.bold(
                      11,
                      highlighted ? color : ChummeColors.textPrimary,
                      tracking: 0.3,
                    ),
                  ),
                  Text(
                    formatMembers(membersCount),
                    maxLines: 1,
                    style: HudText.regular(9, ChummeColors.textMuted),
                  ),
                ],
              ),
            ),
            trailing ??
                const Icon(PhosphorIconsBold.caretRight, size: 14, color: ChummeColors.fog700),
          ],
        ),
      ),
    ),
  );
}

/// A centred line of panel text with an optional pill action (RN
/// `bodyState` + `PillButton`): loading, empty and error states.
class PanelMessage extends StatelessWidget {
  const PanelMessage({super.key, required this.text, this.color, this.action, this.onAction});

  final String text;
  final Color? color;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 10),
    child: Column(
      spacing: 8,
      children: [
        Text(text, textAlign: TextAlign.center, style: HudText.regular(10, ChummeColors.textMuted)),
        if (action != null && onAction != null)
          OutlinedButton(
            onPressed: onAction,
            style: OutlinedButton.styleFrom(
              foregroundColor: color,
              side: BorderSide(color: (color ?? ChummeColors.brandPrimary).withValues(alpha: 0.6)),
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
            ),
            child: Text(action!, style: HudText.bold(9, color ?? ChummeColors.brandPrimary)),
          ),
      ],
    ),
  );
}

/// The Circles on screen once the camera settles, biggest first. Reports the
/// row at the top of the list as it scrolls, so the map can mark that Circle.
/// Port of RN `callout-panel/InViewPanel.tsx`.
class InViewPanel extends StatefulWidget {
  const InViewPanel({
    super.key,
    required this.items,
    required this.total,
    required this.width,
    required this.focusedId,
    required this.collapsed,
    required this.onToggleCollapsed,
    required this.onFocusChange,
    required this.onSelect,
    this.onLongPress,
  });

  /// Biggest first, already capped at [inViewMax].
  final List<CommunityPoint> items;

  /// Everything in view, including what the cap left out.
  final int total;
  final double width;
  final String? focusedId;
  final bool collapsed;
  final VoidCallback onToggleCollapsed;

  /// Fired when a different row reaches the top, or none is left.
  final ValueChanged<String?> onFocusChange;
  final ValueChanged<CommunityPoint> onSelect;
  final ValueChanged<CommunityPoint>? onLongPress;

  @override
  State<InViewPanel> createState() => _InViewPanelState();
}

class _InViewPanelState extends State<InViewPanel> {
  final _scroll = ScrollController();
  String? _reported = '';

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_reportFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reportFocus());
  }

  @override
  void didUpdateWidget(InViewPanel old) {
    super.didUpdateWidget(old);
    // A new set of Circles is a new list, not a reshuffle of the one being
    // read, so it starts from the top.
    final sameIds =
        old.items.length == widget.items.length &&
        Iterable<int>.generate(widget.items.length)
            .every((i) => old.items[i].id == widget.items[i].id);
    if (!sameIds && _scroll.hasClients) _scroll.jumpTo(0);
    if (!sameIds || old.collapsed != widget.collapsed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reportFocus());
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The first row whose middle hasn't scrolled past the top edge. Deduped so
  /// the map only hears about changes.
  void _reportFocus() {
    if (!mounted) return;
    String? next;
    if (!widget.collapsed && widget.items.isNotEmpty) {
      final offset = _scroll.hasClients ? _scroll.offset : 0.0;
      final index = ((offset - panelRowH / 2) / panelRowH).ceil().clamp(0, widget.items.length - 1);
      next = widget.items[index].id;
    }
    if (next != _reported) {
      _reported = next;
      widget.onFocusChange(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    const accent = ChummeColors.brandPrimary;
    final total = widget.total;
    final circles = total == 1 ? 'CIRCLE' : 'CIRCLES';

    if (widget.collapsed) {
      return Semantics(
        button: true,
        label: '$total ${circles.toLowerCase()} in view. Show the list.',
        excludeSemantics: true,
        child: PanelFrame(
          accent: accent,
          radius: 22,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: widget.onToggleCollapsed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 7,
                children: [
                  const PanelDot(accent),
                  Text(
                    '$total $circles IN VIEW',
                    style: HudText.bold(10, ChummeColors.textPrimary),
                  ),
                  const Icon(
                    PhosphorIconsBold.caretUp,
                    size: 12,
                    color: ChummeColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return PanelFrame(
      accent: accent,
      width: widget.width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTitleRow(
            color: accent,
            title: 'CIRCLES IN VIEW · $total',
            actions: [
              PanelIconButton(
                icon: PhosphorIconsBold.caretDown,
                tooltip: 'Hide the list',
                onPressed: widget.onToggleCollapsed,
              ),
            ],
          ),
          if (widget.items.isEmpty)
            const PanelMessage(text: 'No circles in view. Zoom out or pan to find some.')
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: _inViewListMaxH),
              child: ListView(
                controller: _scroll,
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                children: [
                  for (final item in widget.items)
                    PanelRow.circle(
                      item,
                      highlighted: item.id == widget.focusedId,
                      semanticNote: item.id == widget.focusedId ? ' Marked on the map.' : '',
                      onTap: () => widget.onSelect(item),
                      onLongPress: widget.onLongPress == null
                          ? null
                          : () => widget.onLongPress!(item),
                    ),
                  if (total > widget.items.length)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        '+${total - widget.items.length} more · zoom in to narrow it down',
                        textAlign: TextAlign.center,
                        style: HudText.regular(9, ChummeColors.textMuted),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Fades the corner panel between its states.
class GlobePanelSwitcher extends StatelessWidget {
  const GlobePanelSwitcher({super.key, required this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: _enter,
    reverseDuration: const Duration(milliseconds: 140),
    switchInCurve: Curves.easeOutCubic,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.15), end: Offset.zero).animate(animation),
        child: child,
      ),
    ),
    layoutBuilder: (current, previous) =>
        Stack(alignment: Alignment.bottomRight, children: [...previous, ?current]),
    child: child ?? const SizedBox.shrink(),
  );
}
