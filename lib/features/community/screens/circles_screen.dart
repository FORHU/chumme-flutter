import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/env.dart';
import '../../../app/router.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/room_category.dart';
import '../globe/circles_globe.dart';
import '../providers/circle_actions.dart';
import '../providers/circles_providers.dart';
import '../widgets/circle_form/create_circle_sheet.dart';
import '../widgets/circle_form/create_room_sheet.dart';
import '../widgets/circle_list_view.dart';
import '../widgets/circle_row.dart';
import 'circle_search_screen.dart';

/// The Circles tab. Port of RN `app/(tabs)/community/index.tsx`: the globe
/// when a Mapbox token is configured, else (or on demand) the list. + starts a
/// Circle, search finds one, long-press deletes one.
class CirclesScreen extends ConsumerStatefulWidget {
  const CirclesScreen({super.key});

  @override
  ConsumerState<CirclesScreen> createState() => _CirclesScreenState();
}

class _CirclesScreenState extends ConsumerState<CirclesScreen> {
  static const _globeAvailable = Env.mapboxToken != '';

  bool _showGlobe = _globeAvailable;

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

  /// On the globe, fly there and open it; in the list, open its rooms.
  void _show(RoomCategory circle) =>
      _showGlobe ? setState(() => _focus = (id: circle.id)) : _openRooms(circle);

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
  Widget build(BuildContext context) {
    ref.watch(circleLiveUpdatesProvider);
    final categories = ref.watch(categoriesProvider);

    // A failed load falls through to the list, which has the error state and Retry.
    final globe = _showGlobe && !categories.hasError;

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
        if (_globeAvailable)
          Positioned(
            // Below the header when the globe runs under it.
            top: MediaQuery.paddingOf(context).top + 12,
            right: 12,
            child: IconButton.filledTonal(
              tooltip: _showGlobe ? 'Show list' : 'Show globe',
              icon: Icon(_showGlobe ? PhosphorIconsBold.list : PhosphorIconsBold.globe),
              onPressed: () => setState(() => _showGlobe = !_showGlobe),
            ),
          ),
      ],
    );
  }
}
