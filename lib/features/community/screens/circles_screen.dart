import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/env.dart';
import '../../../app/router.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/room_category.dart';
import '../designs/circles_design.dart';
import '../designs/design01/design01_circles_view.dart';
import '../designs/design02/design02_circles_view.dart';
import '../designs/design03/design03_circles_view.dart';
import '../globe/circles_globe.dart';
import '../providers/circle_actions.dart';
import '../providers/circles_providers.dart';
import '../widgets/circle_form/create_circle_sheet.dart';
import '../widgets/circle_form/create_room_sheet.dart';
import '../widgets/circle_list_view.dart';
import '../widgets/circle_row.dart';
import 'circle_search_screen.dart';

/// The Circles tab. Port of RN `app/(tabs)/community/index.tsx`: the globe
/// when a Mapbox token is configured, else the list. + starts a Circle, search
/// finds one, long-press deletes one. The swatch button switches between the
/// tab's designs ([CirclesDesign]).
class CirclesScreen extends ConsumerStatefulWidget {
  const CirclesScreen({super.key});

  @override
  ConsumerState<CirclesScreen> createState() => _CirclesScreenState();
}

class _CirclesScreenState extends ConsumerState<CirclesScreen> {
  static const _globeAvailable = Env.mapboxToken != '';

  /// The Designs button's distance below the status bar: past every
  /// design's header, over the globe's top-left.
  static const _designsButtonTop = 172.0;

  /// Asks the globe to open and fly to a Circle; a new record asks again.
  ({String id})? _focus;

  List<RoomCategory> get _circles => ref.read(categoriesProvider).value ?? const [];

  void _openRooms(RoomCategory circle) =>
      context.push(Routes.subcategoryLocation(categoryId: circle.id, categoryName: circle.name));

  void _openRoom(RoomSubCategory room) => context.push(
    Routes.chatRoomLocation(
      roomId: room.id,
      roomName: room.name,
      liveVideoId: room.isLive ? room.activeVideoId : null,
    ),
  );

  /// On a globe, fly there and open it; in the list, open its rooms. Design 01
  /// has its own fallback when there's no globe.
  void _show(RoomCategory circle) =>
      _globeAvailable || ref.read(circlesDesignProvider) != CirclesDesign.main
      ? setState(() => _focus = (id: circle.id))
      : _openRooms(circle);

  Future<void> _create() async {
    final created = await showCreateCircleSheet(
      context,
      existingNames: _circles.map((c) => c.name),
    );
    if (created != null && mounted) _show(created);
  }

  Future<void> _search() async {
    final outcome = await showCircleSearch(context, circles: _circles);
    if (!mounted) return;
    switch (outcome) {
      case PickedCircle(:final circle):
        _show(circle);
      case StartCircle():
        await _create();
      case null:
        break;
    }
  }

  void _delete(RoomCategory circle) => confirmDeleteCircle(context, ref, circle);

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      _design(context),
      // One spot for every design, so flipping between them to compare
      // leaves the button under the finger.
      Positioned(
        top: MediaQuery.paddingOf(context).top + _designsButtonTop,
        left: 16,
        child: Material(
          type: MaterialType.transparency,
          child: IconButton.filledTonal(
            tooltip: 'Designs',
            icon: const Icon(PhosphorIconsBold.swatches),
            onPressed: () => showCirclesDesignPicker(context, ref),
          ),
        ),
      ),
    ],
  );

  Widget _design(BuildContext context) {
    ref.watch(circleLiveUpdatesProvider);
    final categories = ref.watch(categoriesProvider);

    switch (ref.watch(circlesDesignProvider)) {
      case CirclesDesign.design01:
        return Scaffold(
          body: Design01CirclesView(
            onSearch: _search,
            onCreate: _create,
            onOpenRooms: _openRooms,
            onDelete: _delete,
            focusRequest: _focus,
          ),
        );
      case CirclesDesign.design02:
        return Scaffold(
          body: Design02CirclesView(
            onSearch: _search,
            onCreate: _create,
            onOpenRooms: _openRooms,
            onDelete: _delete,
            focusRequest: _focus,
          ),
        );
      case CirclesDesign.design03:
        return Scaffold(
          body: Design03CirclesView(
            onSearch: _search,
            onCreate: _create,
            onOpenRooms: _openRooms,
            onDelete: _delete,
            focusRequest: _focus,
          ),
        );
      case CirclesDesign.main:
        break;
    }

    // A failed load falls through to the list, which has the error state and Retry.
    final globe = _globeAvailable && !categories.hasError;

    return Scaffold(
      // The globe runs under the header, as in RN, so its rounded corners show
      // the map rather than a black gap. The body's MediaQuery padding then
      // carries the header's height, and HomeShell's carries the tab bar's.
      extendBodyBehindAppBar: globe,
      appBar: ChummeSearchAppBar(
        title: 'Circles',
        onSearchPressed: _search,
        actions: [
          IconButton(
            tooltip: 'Create',
            onPressed: _create,
            icon: const Icon(PhosphorIconsRegular.plus),
          ),
        ],
      ),
      // A Builder, for the body's MediaQuery rather than the screen's.
      body: Builder(builder: (context) => _body(context, categories, globe: globe)),
    );
  }

  Widget _body(
    BuildContext context,
    AsyncValue<List<RoomCategory>> categories, {
    required bool globe,
  }) {
    return Stack(
      children: [
        if (globe)
          CirclesGlobe(
            categories: categories.value ?? const [],
            isLoading: categories.isLoading && !categories.hasValue,
            focusRequest: _focus,
            onOpenRoom: _openRoom,
            onCreateRoom: (circle) => showCreateRoomSheet(context, circleId: circle.id),
            onDeleteRoom: (room) => confirmDeleteRoom(context, ref, room),
            onLongPressCircle: _delete,
            onCreateCircle: _create,
          )
        else
          // The list stops above the tab bar instead of running under it.
          SafeArea(
            top: false,
            child: CircleListView<RoomCategory>(
              items: categories,
              query: '',
              matches: (_, _) => true,
              onRefresh: () => ref.refresh(categoriesProvider.future),
              errorTitle: 'Unable to load circles',
              emptyIcon: PhosphorIconsRegular.planet,
              emptyTitle: 'No circles yet',
              emptySubtitle: 'Tap + to start the first one.',
              itemBuilder: (context, category, index) => CircleRow(
                name: category.name,
                membersCount: category.membersCount,
                color: circleColor(category, index),
                imageUrl: category.imageUrl,
                emojiIcon: category.emojiIcon,
                fallbackEmoji: '🌍',
                tag: category.tags.firstOrNull,
                onPressed: () => _openRooms(category),
                onLongPress: () => _delete(category),
                longPressHint: 'Delete',
              ),
            ),
          ),
      ],
    );
  }
}
