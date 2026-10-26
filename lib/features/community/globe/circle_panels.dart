import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/color_utils.dart';
import '../../../ds/debouncer.dart';
import '../../../ds/tokens.dart';
import '../data/room_category.dart';
import '../providers/circles_providers.dart';
import 'community_geo.dart';
import 'globe_panels.dart';
import 'hud_text.dart';

/// An opened Circle in the globe's corner: its description, and its rooms to
/// search, open, add to or (long-press) delete. Port of RN `CalloutPanel` +
/// `callout-panel/DetailBody.tsx`.
///
/// [onBack] when it was picked from a "circles here" list; otherwise
/// [nearbyCount] offers the Circles sharing its spot that didn't get a plate.
/// [onActivity] fires on scroll and touch, so the plate keeps its highlight
/// while the panel is being read.
class CircleDetailPanel extends ConsumerStatefulWidget {
  const CircleDetailPanel({
    super.key,
    required this.point,
    required this.width,
    required this.onClose,
    required this.onOpenRoom,
    required this.onCreateRoom,
    required this.onDeleteRoom,
    required this.onActivity,
    this.onBack,
    this.nearbyCount = 0,
    this.onShowNearby,
  });

  final CommunityPoint point;
  final double width;
  final VoidCallback onClose;
  final ValueChanged<RoomSubCategory> onOpenRoom;
  final VoidCallback onCreateRoom;
  final ValueChanged<RoomSubCategory> onDeleteRoom;
  final VoidCallback onActivity;
  final VoidCallback? onBack;
  final int nearbyCount;
  final VoidCallback? onShowNearby;

  @override
  ConsumerState<CircleDetailPanel> createState() => _CircleDetailPanelState();
}

class _CircleDetailPanelState extends ConsumerState<CircleDetailPanel> {
  bool _searching = false;
  String _query = '';
  final _debounce = Debouncer();

  @override
  void dispose() {
    _debounce.cancel();
    super.dispose();
  }

  void _toggleSearch() => setState(() {
    _searching = !_searching;
    if (!_searching) {
      _debounce.cancel();
      _query = '';
    }
  });

  @override
  Widget build(BuildContext context) {
    final point = widget.point;
    final color = point.color;
    final rooms = ref.watch(subcategoriesProvider(point.id));
    final all = rooms.value ?? const <RoomSubCategory>[];
    final visible = all.where((r) => r.matches(_query)).toList();
    final description = point.category.description?.trim();

    final Widget list;
    if (rooms.isLoading && !rooms.hasValue) {
      list = Padding(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: color),
          ),
        ),
      );
    } else if (rooms.hasError && !rooms.hasValue) {
      list = PanelMessage(
        text: "Couldn't load sub-categories.",
        color: color,
        action: 'RETRY',
        onAction: () => ref.invalidate(subcategoriesProvider(point.id)),
      );
    } else if (visible.isEmpty) {
      list = _query.trim().isNotEmpty
          ? const PanelMessage(text: 'Nothing matches that search.')
          : PanelMessage(
              text: 'No sub-categories yet.',
              color: color,
              action: '+ NEW',
              onAction: widget.onCreateRoom,
            );
    } else {
      list = NotificationListener<ScrollNotification>(
        onNotification: (_) {
          widget.onActivity();
          return false;
        },
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
          children: [
            for (final room in visible)
              PanelRow(
                color: parseHexColor(room.colorHex) ?? color,
                imageUrl: room.imageUrl,
                emoji: room.emojiIcon ?? '🎤',
                name: room.name,
                membersCount: room.membersCount,
                onTap: () => widget.onOpenRoom(room),
                onLongPress: () => widget.onDeleteRoom(room),
                trailing: room.isLive ? const _LiveTag() : null,
              ),
          ],
        ),
      );
    }

    return Listener(
      onPointerDown: (_) => widget.onActivity(),
      child: PanelFrame(
        accent: color,
        width: widget.width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelTitleRow(
              color: color,
              title: point.category.name.toUpperCase(),
              actions: [
                PanelIconButton(
                  icon: PhosphorIconsBold.x,
                  tooltip: 'Close',
                  onPressed: widget.onClose,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  if (widget.onBack != null)
                    _HeadingButton(
                      color: color,
                      icon: PhosphorIconsBold.caretLeft,
                      label: 'CIRCLES HERE',
                      semanticLabel: 'Back to the circles here',
                      onPressed: widget.onBack!,
                    )
                  else if (widget.nearbyCount > 0 && widget.onShowNearby != null)
                    _HeadingButton(
                      color: color,
                      icon: PhosphorIconsBold.squaresFour,
                      label: '+${widget.nearbyCount} MORE HERE',
                      semanticLabel:
                          '${widget.nearbyCount} more ${widget.nearbyCount == 1 ? 'circle' : 'circles'} here. Show the list.',
                      onPressed: widget.onShowNearby!,
                    ),
                  Text(
                    description == null || description.isEmpty ? 'No description yet' : description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: HudText.regular(10, ChummeColors.textMuted),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _searching
                            ? TextField(
                                autofocus: true,
                                autocorrect: false,
                                onChanged: (q) => _debounce(() => setState(() => _query = q)),
                                style: HudText.regular(11, ChummeColors.textPrimary),
                                decoration: const InputDecoration(
                                  isDense: true,
                                  hintText: 'Search sub-categories',
                                ),
                              )
                            : Text(
                                'SUB-CATEGORIES${all.isNotEmpty ? ' · ${all.length}' : ''}',
                                style: HudText.bold(9, color),
                              ),
                      ),
                      PanelIconButton(
                        icon: _searching ? PhosphorIconsBold.x : PhosphorIconsBold.magnifyingGlass,
                        tooltip: _searching ? 'Close search' : 'Search sub-categories',
                        onPressed: _toggleSearch,
                      ),
                      PanelIconButton(
                        icon: PhosphorIconsBold.plus,
                        tooltip: 'Add sub-category',
                        onPressed: widget.onCreateRoom,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Flexible(child: list),
          ],
        ),
      ),
    );
  }
}

/// Everything on one spot of the globe: a tapped cluster, or an opened
/// Circle's neighbours. Picking one opens it, with a way back here. Port of RN
/// `callout-panel/ClusterBody.tsx`.
class CirclesHerePanel extends StatefulWidget {
  const CirclesHerePanel({
    super.key,
    required this.points,
    required this.width,
    required this.onSelect,
    required this.onClose,
    this.highlightId,
  });

  final List<CommunityPoint> points;
  final double width;
  final ValueChanged<CommunityPoint> onSelect;
  final VoidCallback onClose;

  /// The Circle this list was opened from, marked and scrolled to.
  final String? highlightId;

  @override
  State<CirclesHerePanel> createState() => _CirclesHerePanelState();
}

class _CirclesHerePanelState extends State<CirclesHerePanel> {
  /// Starts at the highlighted row, so the one you tapped is in sight.
  late final _scroll = ScrollController(
    initialScrollOffset: switch (widget.points.indexWhere((p) => p.id == widget.highlightId)) {
      final i when i > 0 => i * panelRowH - 8,
      _ => 0,
    },
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A group, not one Circle, so it wears the brand accent.
    const accent = ChummeColors.brandPrimary;
    final points = widget.points;
    final highlightId = widget.highlightId;
    return PanelFrame(
      accent: accent,
      width: widget.width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTitleRow(
            color: accent,
            title: '${points.length} ${points.length == 1 ? 'CIRCLE' : 'CIRCLES'} HERE',
            actions: [
              PanelIconButton(
                icon: PhosphorIconsBold.x,
                tooltip: 'Close',
                onPressed: widget.onClose,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
            child: Text(
              highlightId != null
                  ? 'Everything on this spot. Pick one to see its sub-categories.'
                  : 'Pick one to see its description and sub-categories.',
              maxLines: 2,
              style: HudText.regular(10, ChummeColors.textMuted),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
              children: [
                for (final point in points)
                  PanelRow.circle(
                    point,
                    highlighted: point.id == highlightId,
                    semanticNote: point.id == highlightId ? ' The one you tapped.' : '',
                    onTap: () => widget.onSelect(point),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeadingButton extends StatelessWidget {
  const _HeadingButton({
    required this.color,
    required this.icon,
    required this.label,
    required this.semanticLabel,
    required this.onPressed,
  });

  final Color color;
  final IconData icon;
  final String label;
  final String semanticLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: semanticLabel,
    excludeSemantics: true,
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(3),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 2,
          children: [
            Icon(icon, size: 12, color: color),
            Text(label, style: HudText.bold(9, color)),
          ],
        ),
      ),
    ),
  );
}

class _LiveTag extends StatelessWidget {
  const _LiveTag();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: ChummePalette.flame500.withValues(alpha: 0.25),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: ChummePalette.flame500.withValues(alpha: 0.6)),
    ),
    child: Text('LIVE', style: HudText.bold(8, ChummePalette.flame500, tracking: 0.5)),
  );
}
