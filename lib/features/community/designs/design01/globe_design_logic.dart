import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/tokens.dart';
import '../../../../app/env.dart';
import '../../../../ds/toast.dart';
import '../../data/circle_location.dart';
import '../../data/room_category.dart';
import '../../globe/community_geo.dart';
import '../../providers/circles_providers.dart';
import 'design01_palette.dart';
import 'design01_widgets.dart';
import 'minimal_globe.dart';
import 'minimal_globe_style.dart';

/// A Circles design built on [MinimalGlobe]. The screen around it owns
/// search, create, delete and navigation; the design owns the filter, the
/// pick and the camera ([GlobeDesignLogic]).
abstract class GlobeDesignView extends ConsumerStatefulWidget {
  const GlobeDesignView({
    super.key,
    required this.onSearch,
    required this.onCreate,
    required this.onOpenRooms,
    required this.onDelete,
    this.focusRequest,
  });

  final VoidCallback onSearch;
  final VoidCallback onCreate;
  final ValueChanged<RoomCategory> onOpenRooms;
  final ValueChanged<RoomCategory> onDelete;

  /// Pick and fly to this Circle (a search pick, one just created). A new
  /// record asks again.
  final ({String id})? focusRequest;
}

const double _cardGap = 12;
const double inViewSheetPad = 20;

/// Circle cards across a phone: two whole ones, and this much of a third
/// peeking in to say the row scrolls.
const double _cardsAcross = 2.3;

/// A card's width for a screen [width]: [_cardsAcross] cards and their gaps
/// fill what's right of the leading padding.
double _cardWidth(double width) => (width - inViewSheetPad - _cardGap * 2) / _cardsAcross;

/// State shared by the minimal-globe designs: the tag filter, the picked
/// Circle, the Circles on screen, and the globe area and "In view" sheet
/// that show them.
mixin GlobeDesignLogic<W extends GlobeDesignView> on ConsumerState<W> {
  static const globeAvailable = Env.mapboxToken != '';

  final globeKey = GlobalKey<MinimalGlobeState>();

  /// Wraps the design's header, which floats see-through over the globe; its
  /// measured height keeps the globe below it.
  final headerKey = GlobalKey();
  double? _headerH;
  final _carousel = ScrollController();

  /// The "In view" carousel's controller, for a design laying out its own
  /// row of the Circles in view: a pick scrolls it to the picked card.
  ScrollController get inViewCarousel => _carousel;

  String? tag;
  String? selectedId;
  bool expanded = false;
  List<CommunityPoint> inView = const [];
  ({String id})? _handledFocus;

  // Memoised so the globe only re-pushes data when something changed.
  List<RoomCategory>? _placedFrom;
  List<CommunityPoint> placed = const [];
  String? _filteredBy;
  List<CommunityPoint> filtered = const [];
  List<String> tags = const [];

  @override
  void dispose() {
    _carousel.dispose();
    super.dispose();
  }

  /// Places [circles] and applies the filter. Call at the top of build.
  void prepare(List<RoomCategory> circles) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureHeader());
    if (!identical(circles, _placedFrom)) {
      _placedFrom = circles;
      placed = placeCommunities(circles);
      tags = topTags(circles);
      if (tag != null && !tags.contains(tag)) tag = null;
      _filteredBy = '\u0000'; // force a refilter
    }
    if (_filteredBy != tag) {
      _filteredBy = tag;
      filtered = tag == null ? placed : placed.where((p) => circleTag(p.category) == tag).toList();
    }
    _applyFocusRequest();
  }

  void _measureHeader() {
    if (!mounted) return;
    final box = headerKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final h = box.size.height;
    if (h != _headerH) setState(() => _headerH = h);
  }

  Color colorOf(CommunityPoint p) => tagColor(tags, circleTag(p.category));

  void _applyFocusRequest() {
    final request = widget.focusRequest;
    if (request == null || identical(request, _handledFocus)) return;
    final point = placed.where((p) => p.id == request.id).firstOrNull;
    if (point == null) return; // not loaded yet: the next build retries
    _handledFocus = request;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (tag != null && circleTag(point.category) != tag) setState(() => tag = null);
      pick(point);
    });
  }

  /// Whether picking a Circle on the whole globe flies in to it. A design
  /// whose zoomed-out bottom can show the pick turns the globe to it
  /// instead ([MinimalGlobeState.focus]), which is far lighter.
  bool get zoomOnPick => true;

  /// How close a pick flies in, when [zoomOnPick].
  double get pickZoom => 2.6;

  void pick(CommunityPoint? point, {bool fly = true}) {
    setState(() => selectedId = point?.id);
    if (point == null) return;
    final globe = globeKey.currentState;
    if (fly && globe != null) {
      unawaited(
        zoomOnPick
            ? globe.flyTo(point.lng, point.lat, zoom: pickZoom)
            : globe.focus(point.lng, point.lat),
      );
    }
    _scrollTo(point);
  }

  /// Brings [point]'s card into view. A long way off, it jumps to within a
  /// card of it first and animates only that last stretch: animating past
  /// dozens of cards builds and drops one on nearly every frame, which
  /// stutters while the globe is moving too.
  void _scrollTo(CommunityPoint point) {
    final i = inView.indexWhere((p) => p.id == point.id);
    if (i < 0 || !_carousel.hasClients) return;
    final position = _carousel.position;
    final stride = _cardStride(context);
    final target = (i * stride).clamp(0.0, position.maxScrollExtent);
    if ((target - position.pixels).abs() < 1) return;
    if ((target - position.pixels).abs() > stride * 2) {
      _carousel.jumpTo(
        (target + (target > position.pixels ? -stride : stride)).clamp(
          0.0,
          position.maxScrollExtent,
        ),
      );
    }
    unawaited(
      _carousel.animateTo(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  void _onInViewChanged(List<CommunityPoint> points) {
    final leading = _leadingCardId();
    setState(() => inView = points);
    WidgetsBinding.instance.addPostFrameCallback((_) => _keepPlace(leading));
  }

  /// The card at the start of the carousel, if it's showing.
  String? _leadingCardId() {
    if (!_carousel.hasClients || inView.isEmpty) return null;
    final i = (_carousel.offset / _cardStride(context)).round();
    return inView[i.clamp(0, inView.length - 1)].id;
  }

  /// Once the Circles in view change, the old offset would land somewhere
  /// arbitrary in a re-sorted list. Instead: the pick, if still in view;
  /// else the card that led the row before; else the start.
  void _keepPlace(String? leadingId) {
    if (!mounted || !_carousel.hasClients) return;
    final selected = inView.where((p) => p.id == selectedId).firstOrNull;
    if (selected != null) return _scrollTo(selected);
    final i = leadingId == null ? -1 : inView.indexWhere((p) => p.id == leadingId);
    final position = _carousel.position;
    final target = (math.max(i, 0) * _cardStride(context)).clamp(0.0, position.maxScrollExtent);
    if ((target - position.pixels).abs() >= 1) _carousel.jumpTo(target);
  }

  Future<void> _locate() async {
    final globe = globeKey.currentState;
    if (globe == null) return;
    final result = await ref.read(circleLocationProvider).locate();
    if (!mounted) return;
    if (result.coords case final c?) {
      await globe.flyTo(c.lng, c.lat, zoom: 3);
    } else {
      showChummeToast(context, "Couldn't find your location");
      await globe.recenter();
    }
  }

  // ── Globe area ────────────────────────────────────────────────────────────

  Widget globeArea(
    AsyncValue<List<RoomCategory>> categories, {
    GlobeHeat heat = GlobeHeat.subtle,
    ValueChanged<bool>? onZoomedOutChanged,
    double lift = 0,
    bool ripples = false,
    bool idleSpin = false,
    bool heatHandover = false,
  }) {
    if (categories.hasError && !categories.hasValue) {
      return _message(
        'Unable to load circles',
        action: TextButton(
          onPressed: () => ref.invalidate(categoriesProvider),
          child: const Text('Retry', style: TextStyle(color: D1Colors.accent)),
        ),
      );
    }
    if (!globeAvailable) return _message('The globe needs a Mapbox token.');
    // Measured after the first frame; the globe's opening fit needs it.
    final headerH = _headerH;
    if (headerH == null) return const SizedBox.expand();
    return Stack(
      children: [
        Positioned.fill(
          child: MinimalGlobe(
            key: globeKey,
            points: filtered,
            colorOf: colorOf,
            heat: heat,
            lift: lift,
            topInset: headerH,
            ripples: ripples,
            idleSpin: idleSpin,
            heatHandover: heatHandover,
            selectedId: selectedId,
            onSelect: (p) => pick(p),
            onLongPress: (p) => widget.onDelete(p.category),
            onInViewChanged: _onInViewChanged,
            onZoomedOutChanged: onZoomedOutChanged,
          ),
        ),
        Positioned(
          right: 16,
          // Top corner: the cards float over the bottom of the globe.
          top: headerH + 12,
          // Steps aside while "See all" is open: the list grows up over it.
          child: IgnorePointer(
            ignoring: expanded,
            child: AnimatedOpacity(
              opacity: expanded ? 0 : 1,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              child: D1MapButton(
                tooltip: 'My location',
                icon: PhosphorIconsBold.crosshair,
                onPressed: _locate,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _message(String text, {Widget? action}) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: const TextStyle(color: D1Colors.textMuted, fontSize: ChummeType.body),
        ),
        ?action,
      ],
    ),
  );

  // ── "In view" sheet ───────────────────────────────────────────────────────

  /// The Circles on screen as a carousel, or with "See all" as a list.
  Widget inViewSheet(BuildContext context, double bottomInset) {
    final count = inView.length;
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: Container(
        // No sheet behind the cards: they float over the globe.
        padding: EdgeInsets.only(bottom: 16 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 44,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: inViewSheetPad),
                child: Row(
                  children: [
                    const Text(
                      'In view',
                      style: TextStyle(
                        shadows: [Shadow(color: ChummePalette.shadow80, blurRadius: 8)],
                        color: D1Colors.text,
                        fontSize: ChummeType.subtitle,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$count ${count == 1 ? 'circle' : 'circles'}',
                      style: const TextStyle(
                        color: D1Colors.textMuted,
                        fontSize: ChummeType.bodySm,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    if (count > 0) seeAllButton(),
                  ],
                ),
              ),
            ),
            if (count == 0)
              SizedBox(
                height: D1CircleCard.height,
                child: Center(
                  child: Text(
                    filtered.isEmpty
                        ? 'No circles here yet. Tap + to start one.'
                        : 'Spin the globe to find circles.',
                    style: const TextStyle(color: D1Colors.textMuted, fontSize: ChummeType.bodySm),
                  ),
                ),
              )
            else if (expanded)
              cardList(context, inView)
            else
              cardRow(context, inView, controller: _carousel),
          ],
        ),
      ),
    );
  }

  /// "See all" / "Show less": opens [expanded] into the [cardList].
  Widget seeAllButton() => TextButton.icon(
    onPressed: () => setState(() => expanded = !expanded),
    iconAlignment: IconAlignment.end,
    icon: Icon(
      expanded ? PhosphorIconsBold.caretDown : PhosphorIconsBold.caretUp,
      size: 14,
      color: D1Colors.accent,
    ),
    label: Text(
      expanded ? 'Show less' : 'See all',
      style: const TextStyle(
        color: D1Colors.accent,
        fontSize: ChummeType.bodySm,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  /// [points] as full-width floating cards in a list, up to just over half
  /// the screen tall, then scrolling.
  ///
  /// Given a fixed height rather than shrink-wrapped, so only the cards on
  /// screen are built: shrink-wrapping builds every card just to measure.
  Widget cardList(BuildContext context, List<CommunityPoint> points) => SizedBox(
    height: math.min(
      MediaQuery.sizeOf(context).height * 0.55,
      points.length * (D1CircleCard.height + _cardGap) - _cardGap,
    ),
    child: ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: inViewSheetPad),
      itemCount: points.length,
      separatorBuilder: (_, _) => const SizedBox(height: _cardGap),
      itemBuilder: (context, i) => SizedBox(height: D1CircleCard.height, child: _card(points[i])),
    ),
  );

  /// [points] as floating cards, two and a bit across, scrolling sideways.
  ///
  /// Each card and the gap after it is one fixed extent, so the list never
  /// measures a card to scroll, and a jump costs no layout of the cards
  /// passed over.
  Widget cardRow(
    BuildContext context,
    List<CommunityPoint> points, {
    ScrollController? controller,
  }) => SizedBox(
    height: D1CircleCard.height,
    child: ListView.builder(
      controller: controller,
      scrollDirection: Axis.horizontal,
      // Room for the cards' shadows, which the list would otherwise clip.
      clipBehavior: Clip.none,
      // The last card's gap already makes up part of the end padding.
      padding: const EdgeInsets.only(left: inViewSheetPad, right: inViewSheetPad - _cardGap),
      itemExtent: _cardStride(context),
      itemCount: points.length,
      findChildIndexCallback: _indexIn(points),
      itemBuilder: (context, i) => Padding(
        key: ValueKey(points[i].id),
        padding: const EdgeInsets.only(right: _cardGap),
        child: _card(points[i]),
      ),
    ),
  );

  /// A card plus the gap after it.
  double _cardStride(BuildContext context) =>
      _cardWidth(MediaQuery.sizeOf(context).width) + _cardGap;

  /// Finds a card's new index when [points] re-sorts, so the cards still in
  /// view keep their elements instead of every moved one being rebuilt.
  ChildIndexGetter _indexIn(List<CommunityPoint> points) => (key) {
    if (key is! ValueKey<String>) return null;
    final i = points.indexWhere((p) => p.id == key.value);
    return i < 0 ? null : i;
  };

  Widget _card(CommunityPoint point) => D1CircleCard(
    point: point,
    color: colorOf(point),
    selected: point.id == selectedId,
    onTap: () {
      if (expanded) setState(() => expanded = false);
      pick(point);
    },
    onJoin: () => widget.onOpenRooms(point.category),
    onLongPress: () => widget.onDelete(point.category),
  );
}
