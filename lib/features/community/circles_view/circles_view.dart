import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ds/tokens.dart';
import '../data/room_category.dart';
import '../globe/community_geo.dart';
import '../providers/circles_providers.dart';
import 'circles_palette.dart';
import 'circles_widgets.dart';
import 'circles_globe_logic.dart';
import 'region_card.dart';
import 'regions.dart';
import 'circles_top_bar.dart';
import 'circles_view_widgets.dart';

/// The Circles tab: tag chips and a search pill over a living globe (a slow
/// turn while idle), with a bottom that follows what the user is doing:
///
/// - whole globe: "Trending" Circles or "Top regions", one tap apart;
/// - zoomed in: the Circles "In view";
/// - a Circle picked: a spotlight card with one clear "Join circle".
class CirclesView extends CirclesGlobeView {
  const CirclesView({
    super.key,
    required super.onSearch,
    required super.onCreate,
    required super.onEnter,
    required super.onManage,
    super.focusRequest,
  });

  @override
  ConsumerState<CirclesView> createState() => _CirclesViewState();
}

/// Trending shows this many of the busiest Circles.
const _trendingMax = 12;

class _CirclesViewState extends ConsumerState<CirclesView> with CirclesGlobeLogic<CirclesView> {
  /// The pick shows on the zoomed-out bottom here, so the globe just turns.
  @override
  bool get zoomOnPick => false;

  bool _zoomedOut = true;
  CirclesDiscover _discover = CirclesDiscover.trending;

  // Derived from [filtered], rebuilt only when it changes.
  Object? _derivedFrom;

  /// The busiest Circles the filter lets through, for "Trending".
  List<CommunityPoint> _trending = const [];
  List<RegionSummary> _regions = const [];
  Map<String?, int> _counts = const {};

  void _derive() {
    if (identical(_derivedFrom, filtered)) return;
    _derivedFrom = filtered;
    _trending =
        ([...filtered]..sort((a, b) => b.category.membersCount.compareTo(a.category.membersCount)))
            .take(_trendingMax)
            .toList();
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
    final d1 = CirclesColors.of(context);

    return ColoredBox(
      color: d1.ground,
      child: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: globeArea(
                  categories,
                  lift: 90,
                  idleSpin: true,
                  onZoomedOutChanged: (out) => setState(() => _zoomedOut = out),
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
                  // "See less" folds the whole top with the bottom: the search
                  // pill shrinks to an icon beside create, the chips tighten.
                  SafeArea(
                    bottom: false,
                    child: CirclesTopBar(
                      points: placed,
                      onCreate: widget.onCreate,
                      onSearch: widget.onSearch,
                      compact: cardsHidden,
                    ),
                  ),
                  const SizedBox(height: 12),
                  CircleTagChips(
                    tags: tags,
                    selected: tag,
                    counts: _counts,
                    compact: cardsHidden,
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
    final zoomedOut = _zoomedOut || !CirclesGlobeLogic.globeAvailable;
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
    final onAccent = CirclesColors.of(context).onAccent;
    return Padding(
      padding: EdgeInsets.only(bottom: 16 + bottomInset),
      child: CirclesSpotlight(
        point: point,
        color: colorOf(point),
        icon: circle.emojiIcon != null
            ? Text(circle.emojiIcon!, style: const TextStyle(fontSize: ChummeType.displayMd))
            : Icon(circleIcon(circle), size: 26, color: onAccent),
        place: placeLabel(point),
        members: compactMembers(circle.membersCount),
        onJoin: () => widget.onEnter(circle),
        onClose: () => pick(null),
      ),
    );
  }

  /// The floating bottom. Whole globe: "Trending | Regions"; zoomed in: the
  /// "Circles in view". "See less" folds the cards away under the heading.
  Widget _panel(
    BuildContext context,
    AsyncValue<List<RoomCategory>> categories,
    double bottomInset, {
    required bool zoomedOut,
  }) {
    final d1 = CirclesColors.of(context);
    final loading = categories.isLoading && !categories.hasValue;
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
                  if (!zoomedOut) ...[
                    Text(
                      'Circles in view',
                      style: TextStyle(
                        color: d1.text,
                        fontSize: ChummeType.subtitle,
                        fontWeight: FontWeight.w800,
                        shadows: d1.titleShadows,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${inView.length}',
                      style: TextStyle(
                        color: d1.textMuted,
                        fontSize: ChummeType.bodySm,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ] else
                    CirclesDiscoverSwitch(
                      value: _discover,
                      // Picking what to discover shows it, folded or not.
                      onChanged: (d) {
                        setState(() => _discover = d);
                        setCardsHidden(false);
                      },
                    ),
                  const Spacer(),
                  cardsToggle(),
                ],
              ),
            ),
          ),
          // Folds to nothing under the heading; the globe stays put behind.
          AnimatedSize(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: cardsHidden
                ? const SizedBox(width: double.infinity)
                : _cards(context, loading, zoomedOut: zoomedOut),
          ),
        ],
      ),
    );
  }

  /// The panel's cards: the Circles in view zoomed in, else Trending or the
  /// top regions.
  Widget _cards(BuildContext context, bool loading, {required bool zoomedOut}) {
    final d1 = CirclesColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        if (!zoomedOut)
          inView.isEmpty
              ? SizedBox(
                  height: GlobeCircleCard.height,
                  child: Center(
                    child: Text(
                      'Spin the globe to find circles.',
                      style: TextStyle(color: d1.textMuted, fontSize: ChummeType.bodySm),
                    ),
                  ),
                )
              : cardRow(context, inView, controller: inViewCarousel)
        else
          SizedBox(
            height: GlobeCircleCard.height,
            child: loading
                ? _skeletonRow()
                : filtered.isEmpty
                ? Center(
                    child: Text(
                      'No circles here yet. Tap + to start one.',
                      style: TextStyle(color: d1.textMuted, fontSize: ChummeType.bodySm),
                    ),
                  )
                : switch (_discover) {
                    CirclesDiscover.trending => cardRow(context, _trending),
                    CirclesDiscover.regions => ListView.separated(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      padding: const EdgeInsets.symmetric(horizontal: inViewSheetPad),
                      itemCount: _regions.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, i) => Align(
                        alignment: Alignment.bottomCenter,
                        child: RegionCard(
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
        color: CirclesColors.of(context).raised.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(18),
      ),
    ),
  );
}
