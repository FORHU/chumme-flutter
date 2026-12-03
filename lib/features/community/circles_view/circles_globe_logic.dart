import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/tokens.dart';
import '../../../app/env.dart';
import '../../../ds/toast.dart';
import '../data/circle_location.dart';
import '../data/room_category.dart';
import '../globe/community_geo.dart';
import '../providers/circles_providers.dart';
import 'circles_palette.dart';
import 'circles_widgets.dart';
import 'circles_globe.dart';
import 'circles_top_bar.dart';

/// A Circles design built on [CirclesGlobe]. The screen around it owns
/// search, create, manage and navigation; the design owns the filter, the
/// pick and the camera ([CirclesGlobeLogic]).
abstract class CirclesGlobeView extends ConsumerStatefulWidget {
  const CirclesGlobeView({
    super.key,
    required this.onSearch,
    required this.onCreate,
    required this.onEnter,
    required this.onManage,
    this.focusRequest,
  });

  final VoidCallback onSearch;
  final VoidCallback onCreate;
  final ValueChanged<RoomCategory> onEnter;

  /// Long-press: the owner's options, else delete.
  final ValueChanged<RoomCategory> onManage;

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

/// State behind the Circles view: the tag filter, the picked
/// Circle, the Circles on screen, and the globe area and "In view" sheet
/// that show them.
mixin CirclesGlobeLogic<W extends CirclesGlobeView> on ConsumerState<W> {
  static const globeAvailable = Env.mapboxToken != '';

  final globeKey = GlobalKey<CirclesGlobeState>();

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

  /// The bottom's cards are folded away ([cardsToggle]), leaving the globe
  /// clear. Kept across zooming in and out: it's the user's choice.
  bool cardsHidden = false;

  /// The header is folding or unfolding ([setCardsHidden]): its height is in
  /// motion, so it isn't measured. The globe stays put behind it.
  bool _headerFolding = false;
  Timer? _foldTimer;
  Timer? _browseTimer;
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
    _foldTimer?.cancel();
    _browseTimer?.cancel();
    _carousel.dispose();
    super.dispose();
  }

  /// Folds ([hidden]) or unfolds the bottom's cards and the top's buttons
  /// together: "See less" clears the globe from both ends.
  void setCardsHidden(bool hidden) {
    if (hidden == cardsHidden) return;
    // The header changes height while it animates. Measuring it each frame
    // would drag the globe's camera along, so wait for it to settle; folded,
    // the globe keeps the room the full header gave it.
    _headerFolding = true;
    _foldTimer?.cancel();
    _foldTimer = Timer(circlesCompactDuration + const Duration(milliseconds: 40), () {
      _headerFolding = false;
    });
    setState(() => cardsHidden = hidden);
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
    // Folded, the header is shorter, but the globe keeps the full header's room.
    if (!mounted || _headerFolding || cardsHidden) return;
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
  /// instead ([CirclesGlobeState.focus]), which is far lighter.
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
    ValueChanged<bool>? onZoomedOutChanged,
    double lift = 0,
    bool idleSpin = false,
  }) {
    if (categories.hasError && !categories.hasValue) {
      return _message(
        'Unable to load circles',
        action: TextButton(
          onPressed: () => ref.invalidate(categoriesProvider),
          child: Text('Retry', style: TextStyle(color: CirclesColors.of(context).accent)),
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
          child: CirclesGlobe(
            key: globeKey,
            points: filtered,
            colorOf: colorOf,
            lift: lift,
            topInset: headerH,
            idleSpin: idleSpin,
            selectedId: selectedId,
            onSelect: (p) => pick(p),
            onLongPress: (p) => widget.onManage(p.category),
            onInViewChanged: _onInViewChanged,
            onZoomedOutChanged: onZoomedOutChanged,
            onBrowseBoundsChanged: (bounds) {
              _browseTimer?.cancel();
              _browseTimer = Timer(const Duration(milliseconds: 350), () {
                if (mounted) ref.read(circleBrowseBoundsProvider.notifier).set(bounds);
              });
            },
          ),
        ),
        AnimatedPositioned(
          right: 16,
          // Top corner: the cards float over the bottom of the globe. Under
          // the header, so it rides up with it as "See less" folds it.
          top: headerH + 12 - (cardsHidden ? circlesFoldSavings : 0),
          duration: circlesCompactTime(context),
          curve: circlesCompactCurve,
          child: GlobeMapButton(
            tooltip: 'My location',
            icon: PhosphorIconsBold.crosshair,
            onPressed: _locate,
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
          style: TextStyle(color: CirclesColors.of(context).textMuted, fontSize: ChummeType.body),
        ),
        ?action,
      ],
    ),
  );

  // ── Card lists ────────────────────────────────────────────────────────────

  /// "See less" folds the bottom's cards away ([cardsHidden]) for a clearer
  /// globe; "See more" brings them back.
  Widget cardsToggle() {
    final accent = CirclesColors.of(context).accent;
    return TextButton.icon(
      onPressed: () => setCardsHidden(!cardsHidden),
      iconAlignment: IconAlignment.end,
      icon: Icon(
        cardsHidden ? PhosphorIconsBold.caretUp : PhosphorIconsBold.caretDown,
        size: 14,
        color: accent,
      ),
      label: Text(
        cardsHidden ? 'See more' : 'See less',
        style: TextStyle(color: accent, fontSize: ChummeType.bodySm, fontWeight: FontWeight.w700),
      ),
    );
  }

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
    height: GlobeCircleCard.height,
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

  Widget _card(CommunityPoint point) => GlobeCircleCard(
    point: point,
    color: colorOf(point),
    selected: point.id == selectedId,
    onTap: () => pick(point),
    onJoin: () => widget.onEnter(point.category),
    onLongPress: () => widget.onManage(point.category),
  );
}
