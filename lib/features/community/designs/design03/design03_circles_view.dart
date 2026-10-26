import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../ds/tokens.dart';
import '../../data/room_category.dart';
import '../../globe/community_geo.dart';
import '../../providers/circles_providers.dart';
import '../design01/design01_palette.dart';
import '../design01/design01_widgets.dart';
import '../design01/globe_design_logic.dart';
import '../design01/minimal_globe_style.dart';
import '../design02/region_card.dart';
import '../design02/regions.dart';
import 'design03_widgets.dart';

/// Design 03 of the Circles tab: Design 01's chips and Design 02's search
/// over a living globe (medium heat, a slow turn while idle), with a bottom that follows what the user is doing:
///
/// - whole globe: "Trending" Circles or "Top regions", one tap apart;
/// - zoomed in: the Circles "In view";
/// - a Circle picked: a spotlight card with one clear "Join circle".
class Design03CirclesView extends GlobeDesignView {
  const Design03CirclesView({
    super.key,
    required super.onSearch,
    required super.onCreate,
    required super.onOpenRooms,
    required super.onDelete,
    super.focusRequest,
  });

  @override
  ConsumerState<Design03CirclesView> createState() => _Design03CirclesViewState();
}

/// Trending shows this many of the busiest Circles.
const _trendingMax = 12;

class _Design03CirclesViewState extends ConsumerState<Design03CirclesView>
    with GlobeDesignLogic<Design03CirclesView> {
  /// The pick shows on the zoomed-out bottom here, so the globe just turns.
  @override
  bool get zoomOnPick => false;

  bool _zoomedOut = true;
  D3Discover _discover = D3Discover.trending;

  // Derived from [filtered], rebuilt only when it changes.
  Object? _derivedFrom;

  /// Every Circle the filter lets through, busiest first, for "See all".
  List<CommunityPoint> _all = const [];
  List<CommunityPoint> _trending = const [];
  List<RegionSummary> _regions = const [];
  Map<String?, int> _counts = const {};

  void _derive() {
    if (identical(_derivedFrom, filtered)) return;
    _derivedFrom = filtered;
    _all = [...filtered]
      ..sort((a, b) => b.category.membersCount.compareTo(a.category.membersCount));
    _trending = _all.take(_trendingMax).toList();
    _regions = summariseRegions(filtered);
    _counts = {
      null: placed.length,
      for (final t in tags) t: placed.where((p) => circleTag(p.category) == t).length,
    };
  }

  void _showRegion(RegionSummary summary) {
    final r = summary.region;
    unawaited(globeKey.currentState?.flyTo(r.lng, r.lat, zoom: r.zoom));
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider);
    prepare(categories.value ?? const []);
    _derive();
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return ColoredBox(
      color: D1Colors.ground,
      child: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: globeArea(
                  categories,
                  heat: GlobeHeat.medium,
                  lift: 90,
                  idleSpin: true,
                  onZoomedOutChanged: (out) => setState(() {
                    _zoomedOut = out;
                    // Each bottom opens collapsed.
                    expanded = false;
                  }),
                ),
              ),
              // The globe runs on under the floating bottom.
              SizedBox(height: bottomInset),
            ],
          ),
          // The header floats see-through over the globe; its height keeps
          // the globe fitted below it.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            // Its own layer, so it isn't repainted with the panels below.
            child: RepaintBoundary(
              key: headerKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SafeArea(
                    bottom: false,
                    child: D3Header(points: placed, onCreate: widget.onCreate),
                  ),
                  D3SearchPill(onSearch: widget.onSearch),
                  const SizedBox(height: 12),
                  D1TagChips(
                    tags: tags,
                    selected: tag,
                    counts: _counts,
                    onSelect: (t) => setState(() => tag = t),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: RepaintBoundary(child: _bottom(context, categories, bottomInset)),
          ),
        ],
      ),
    );
  }

  Widget _bottom(
    BuildContext context,
    AsyncValue<List<RoomCategory>> categories,
    double bottomInset,
  ) {
    final selected = placed.where((p) => p.id == selectedId).firstOrNull;
    final zoomedOut = _zoomedOut || !GlobeDesignLogic.globeAvailable;
    final (key, child) = switch (selected) {
      final p? => ('spotlight-${p.id}', _spotlight(p, bottomInset)),
      null when zoomedOut => (
        'discover',
        _panel(context, categories, bottomInset, zoomedOut: true),
      ),
      null => ('in-view', _panel(context, categories, bottomInset, zoomedOut: false)),
    };
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.12), end: Offset.zero).animate(animation),
          child: child,
        ),
      ),
      layoutBuilder: (current, previous) =>
          Stack(alignment: Alignment.bottomCenter, children: [...previous, ?current]),
      child: KeyedSubtree(key: ValueKey(key), child: child),
    );
  }

  Widget _spotlight(CommunityPoint point, double bottomInset) {
    final circle = point.category;
    return Padding(
      padding: EdgeInsets.only(bottom: 16 + bottomInset),
      child: D3Spotlight(
        point: point,
        color: colorOf(point),
        icon: circle.emojiIcon != null
            ? Text(circle.emojiIcon!, style: const TextStyle(fontSize: ChummeType.displayMd))
            : Icon(circleIcon(circle), size: 26, color: D1Colors.onAccent),
        place: placeLabel(point),
        members: compactMembers(circle.membersCount),
        onJoin: () => widget.onOpenRooms(circle),
        onClose: () => pick(null),
      ),
    );
  }

  /// The floating bottom. Whole globe: "Trending | Regions", or with
  /// "See all" every Circle. Zoomed in: the same layout as "Circles in view".
  Widget _panel(
    BuildContext context,
    AsyncValue<List<RoomCategory>> categories,
    double bottomInset, {
    required bool zoomedOut,
  }) {
    final loading = categories.isLoading && !categories.hasValue;
    final list = zoomedOut ? _all : inView;
    return Padding(
      padding: EdgeInsets.only(bottom: 16 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: inViewSheetPad, right: 8),
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  if (expanded || !zoomedOut) ...[
                    Text(
                      zoomedOut ? 'All circles' : 'Circles in view',
                      style: const TextStyle(
                        color: D1Colors.text,
                        fontSize: ChummeType.subtitle,
                        fontWeight: FontWeight.w800,
                        shadows: [Shadow(color: ChummePalette.shadow80, blurRadius: 8)],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${list.length}',
                      style: const TextStyle(
                        color: D1Colors.textMuted,
                        fontSize: ChummeType.bodySm,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ] else
                    D3DiscoverSwitch(
                      value: _discover,
                      onChanged: (d) => setState(() => _discover = d),
                    ),
                  const Spacer(),
                  if (list.isNotEmpty) seeAllButton(),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (expanded)
            cardList(context, list)
          else if (!zoomedOut)
            inView.isEmpty
                ? const SizedBox(
                    height: D1CircleCard.height,
                    child: Center(
                      child: Text(
                        'Spin the globe to find circles.',
                        style: TextStyle(color: D1Colors.textMuted, fontSize: ChummeType.bodySm),
                      ),
                    ),
                  )
                : cardRow(context, inView, controller: inViewCarousel)
          else
            SizedBox(
              height: D1CircleCard.height,
              child: loading
                  ? _skeletonRow()
                  : filtered.isEmpty
                  ? const Center(
                      child: Text(
                        'No circles here yet. Tap + to start one.',
                        style: TextStyle(color: D1Colors.textMuted, fontSize: ChummeType.bodySm),
                      ),
                    )
                  : switch (_discover) {
                      D3Discover.trending => cardRow(context, _trending),
                      D3Discover.regions => ListView.separated(
                        scrollDirection: Axis.horizontal,
                        clipBehavior: Clip.none,
                        padding: const EdgeInsets.symmetric(horizontal: inViewSheetPad),
                        itemCount: _regions.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, i) => Align(
                          alignment: Alignment.bottomCenter,
                          child: D2RegionCard(
                            summary: _regions[i],
                            rank: i + 1,
                            share: regionShare(_regions, _regions[i]),
                            onTap: () => _showRegion(_regions[i]),
                          ),
                        ),
                      ),
                    },
            ),
        ],
      ),
    );
  }

  /// Reserves the row's space while Circles load, so nothing jumps when they
  /// arrive.
  Widget _skeletonRow() => ListView.separated(
    scrollDirection: Axis.horizontal,
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.symmetric(horizontal: inViewSheetPad),
    itemCount: 3,
    separatorBuilder: (_, _) => const SizedBox(width: 12),
    itemBuilder: (context, _) => Container(
      width: (MediaQuery.sizeOf(context).width - inViewSheetPad - 24) / 2.3,
      decoration: BoxDecoration(
        color: D1Colors.raised.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(18),
      ),
    ),
  );
}
