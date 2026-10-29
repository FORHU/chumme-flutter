import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/env.dart';
import '../../../app/router.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/room_category.dart';
import '../circles_view/circles_view.dart';
import '../providers/circle_actions.dart';
import '../providers/circles_providers.dart';
import '../widgets/circle_form/create_circle_sheet.dart';
import '../widgets/circle_list_view.dart';
import '../widgets/circle_row.dart';
import 'circle_search_screen.dart';

/// The Circles tab: the living globe when a Mapbox token is
/// configured, else the list. + starts a Circle, search finds one,
/// long-press deletes one.
class CirclesScreen extends ConsumerStatefulWidget {
  const CirclesScreen({super.key});

  @override
  ConsumerState<CirclesScreen> createState() => _CirclesScreenState();
}

class _CirclesScreenState extends ConsumerState<CirclesScreen> {
  static const _globeAvailable = Env.mapboxToken != '';

  /// Asks the globe to open and fly to a Circle; a new record asks again.
  ({String id})? _focus;

  List<RoomCategory> get _circles => ref.read(categoriesProvider).value ?? const [];

  bool _entering = false;

  /// Straight into the Circle's chat; there's no rooms list in between.
  Future<void> _enter(RoomCategory circle) async {
    if (_entering) return;
    _entering = true;
    RoomSubCategory? room;
    await runCircleAction(
      context,
      () async => room = await ref.read(circleActionsProvider).chatRoomFor(circle),
      failedTitle: 'Couldn’t open chat',
      fallbackMessage: 'Please try again.',
    );
    _entering = false;
    final r = room;
    if (r == null || !mounted) return;
    await context.push(
      Routes.chatRoomLocation(
        roomId: r.id,
        roomName: circle.name,
        liveVideoId: r.isLive ? r.activeVideoId : null,
      ),
    );
  }

  /// On the globe, fly there and open it; in the list, enter its chat.
  void _show(RoomCategory circle) =>
      _globeAvailable ? setState(() => _focus = (id: circle.id)) : _enter(circle);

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
    if (_globeAvailable) {
      return Scaffold(
        body: CirclesView(
          onSearch: _search,
          onCreate: _create,
          onEnter: _enter,
          onDelete: _delete,
          focusRequest: _focus,
        ),
      );
    }

    final categories = ref.watch(categoriesProvider);
    return Scaffold(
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
      // The list stops above the tab bar instead of running under it.
      body: SafeArea(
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
            onPressed: () => _enter(category),
            onLongPress: () => _delete(category),
            longPressHint: 'Delete',
          ),
        ),
      ),
    );
  }
}
