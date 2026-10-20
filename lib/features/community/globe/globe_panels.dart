import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/tokens.dart';
import '../data/room_category.dart';
import 'community_geo.dart';

/// The panels in the globe's bottom-right corner: the "in view" list while
/// nothing is selected, the selected Circle's card otherwise. Port of RN
/// `callout-panel/InViewPanel.tsx` and the shell of `CalloutPanel.tsx`.

const double panelMaxW = 300;
const double inViewW = 220;
const double inViewMinW = 180;

/// Rows shown before "+N more"; the list scrolls past ~4.
const int inViewMax = 20;
const double _inViewListMaxH = 180;
const double _rowH = 44;

const _enter = Duration(milliseconds: 260);

TextStyle _bold(double size, Color color, {double tracking = 1.1}) => TextStyle(
  fontFamily: ChummeType.family,
  fontWeight: ChummeType.bold,
  fontSize: size,
  letterSpacing: tracking,
  color: color,
);

TextStyle _regular(double size, Color color) =>
    TextStyle(fontFamily: ChummeType.family, fontSize: size, letterSpacing: 0.3, color: color);

BoxDecoration _glass(Color accent, double radius) => BoxDecoration(
  color: ChummeColors.glassSurfaceStrong,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: accent.withValues(alpha: 0.35)),
  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6))],
);

Widget _dot(Color color) => Container(
  width: 7,
  height: 7,
  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
);

/// The Circles on screen once the camera settles, biggest first. Reports the
/// row at the top of the list as it scrolls, so the map can mark that Circle.
class InViewPanel extends StatefulWidget {
  const InViewPanel({
    super.key,
    required this.items,
    required this.total,
    required this.searching,
    required this.width,
    required this.focusedId,
    required this.collapsed,
    required this.onToggleCollapsed,
    required this.onFocusChange,
    required this.onSelect,
  });

  /// Biggest first, already capped at [inViewMax].
  final List<CommunityPoint> items;

  /// Everything in view, including what the cap left out.
  final int total;
  final bool searching;
  final double width;
  final String? focusedId;
  final bool collapsed;
  final VoidCallback onToggleCollapsed;

  /// Fired when a different row reaches the top, or none is left.
  final ValueChanged<String?> onFocusChange;
  final ValueChanged<CommunityPoint> onSelect;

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

  /// The first row whose middle hasn't scrolled past the top edge; rows are a
  /// fixed height, so that's arithmetic. Deduped so the map only hears about
  /// changes.
  void _reportFocus() {
    if (!mounted) return;
    String? next;
    if (!widget.collapsed && widget.items.isNotEmpty) {
      final offset = _scroll.hasClients ? _scroll.offset : 0.0;
      final index = ((offset - _rowH / 2) / _rowH).ceil().clamp(0, widget.items.length - 1);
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
    final noun = widget.searching ? 'MATCH' : 'CIRCLE';
    final plural = widget.searching ? 'MATCHES' : 'CIRCLES';

    if (widget.collapsed) {
      return Semantics(
        button: true,
        label:
            '$total ${total == 1 ? noun.toLowerCase() : plural.toLowerCase()} in view. Show the list.',
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: Ink(
            decoration: _glass(accent, 22),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: widget.onToggleCollapsed,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _dot(accent),
                    const SizedBox(width: 7),
                    Text(
                      '$total ${total == 1 ? noun : plural} IN VIEW',
                      style: _bold(10, ChummeColors.textPrimary),
                    ),
                    const SizedBox(width: 7),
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
        ),
      );
    }

    return Container(
      width: widget.width,
      decoration: _glass(accent, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
            child: Row(
              children: [
                _dot(accent),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    '$plural IN VIEW · $total',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _bold(11, ChummeColors.textPrimary),
                  ),
                ),
                IconButton(
                  tooltip: 'Hide the list',
                  visualDensity: VisualDensity.compact,
                  iconSize: 14,
                  onPressed: widget.onToggleCollapsed,
                  icon: const Icon(PhosphorIconsBold.caretDown, color: ChummeColors.textSecondary),
                ),
              ],
            ),
          ),
          if (widget.items.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 16),
              child: Text(
                widget.searching
                    ? 'No circles here match your search.'
                    : 'No circles in view. Zoom out or pan to find some.',
                textAlign: TextAlign.center,
                style: _regular(10, ChummeColors.textMuted),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: _inViewListMaxH),
              child: ListView(
                controller: _scroll,
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                children: [
                  for (final item in widget.items)
                    _InViewRow(
                      point: item,
                      highlighted: item.id == widget.focusedId,
                      onTap: () => widget.onSelect(item),
                    ),
                  if (total > widget.items.length)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        '+${total - widget.items.length} more · zoom in to narrow it down',
                        textAlign: TextAlign.center,
                        style: _regular(9, ChummeColors.textMuted),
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

class _InViewRow extends StatelessWidget {
  const _InViewRow({required this.point, required this.highlighted, required this.onTap});

  final CommunityPoint point;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cat = point.category;
    final color = point.color;
    final count = cat.membersCount;
    return Semantics(
      button: true,
      selected: highlighted,
      label: '${cat.name}, $count members.${highlighted ? ' Marked on the map.' : ''} Open circle.',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          height: _rowH,
          decoration: BoxDecoration(
            color: highlighted ? color.withValues(alpha: 0.14) : null,
            borderRadius: BorderRadius.circular(4),
          ),
          padding: EdgeInsets.symmetric(horizontal: highlighted ? 6 : 0),
          child: Row(
            children: [
              // A bar, not the tint alone: colour shouldn't carry the meaning by itself.
              if (highlighted) ...[
                Container(
                  width: 2,
                  height: 26,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(1)),
                ),
                const SizedBox(width: 6),
              ],
              _CircleAvatar(category: cat, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cat.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _bold(
                        11,
                        highlighted ? color : ChummeColors.textPrimary,
                        tracking: 0.3,
                      ),
                    ),
                    Text(
                      '$count ${count == 1 ? 'member' : 'members'}',
                      maxLines: 1,
                      style: _regular(9, ChummeColors.textMuted),
                    ),
                  ],
                ),
              ),
              const Icon(PhosphorIconsBold.caretRight, size: 14, color: ChummeColors.fog700),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleAvatar extends StatelessWidget {
  const _CircleAvatar({required this.category, required this.color});

  final RoomCategory category;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final emoji = Center(
      child: Text(category.emojiIcon ?? '🌍', style: const TextStyle(fontSize: 13)),
    );
    return Container(
      width: 26,
      height: 26,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: category.imageUrl == null
          ? emoji
          : Image.network(category.imageUrl!, fit: BoxFit.cover, errorBuilder: (_, _, _) => emoji),
    );
  }
}

/// The selected Circle, in the corner. Stand-in for RN's `CalloutPanel`
/// detail body (rooms list, nearby, create/delete), which isn't ported yet:
/// Open goes to the Circle's rooms screen instead.
class SelectedCirclePanel extends StatelessWidget {
  const SelectedCirclePanel({
    super.key,
    required this.point,
    required this.width,
    required this.onOpen,
    required this.onClose,
  });

  final CommunityPoint point;
  final double width;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final cat = point.category;
    final color = point.color;
    final description = cat.description?.trim();
    return Container(
      width: width,
      decoration: _glass(color, 10),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _dot(color),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  cat.name.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _bold(11, ChummeColors.textPrimary),
                ),
              ),
              IconButton(
                tooltip: 'Close',
                visualDensity: VisualDensity.compact,
                iconSize: 14,
                onPressed: onClose,
                icon: const Icon(PhosphorIconsBold.x, color: ChummeColors.textSecondary),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Row(
              children: [
                _CircleAvatar(category: cat, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${cat.membersCount} ${cat.membersCount == 1 ? 'member' : 'members'}',
                    style: _regular(10, ChummeColors.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          if (description != null && description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 6, 0),
              child: Text(
                description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: _regular(10, ChummeColors.textMuted),
              ),
            ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                ),
                onPressed: onOpen,
                child: const Text('Open circle'),
              ),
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
