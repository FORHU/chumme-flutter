import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/env.dart';
import '../../../app/router.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/room_category.dart';
import '../globe/circles_globe.dart';
import '../providers/circles_providers.dart';
import '../widgets/circle_list_view.dart';
import '../widgets/circle_row.dart';

/// The Circles tab. Port of RN `app/(tabs)/community/index.tsx`: the globe
/// when a Mapbox token is configured, else (or on demand) the list.
///
/// Not ported yet: creating and deleting Circles (the + button, long press).
class CirclesScreen extends ConsumerStatefulWidget {
  const CirclesScreen({super.key});

  @override
  ConsumerState<CirclesScreen> createState() => _CirclesScreenState();
}

class _CirclesScreenState extends ConsumerState<CirclesScreen> {
  static const _globeAvailable = Env.mapboxToken != '';

  String _query = '';
  bool _showGlobe = _globeAvailable;

  void _open(RoomCategory category) => context.push(
    Routes.subcategoryLocation(categoryId: category.id, categoryName: category.name),
  );

  @override
  Widget build(BuildContext context) {
    ref.watch(circleLiveUpdatesProvider);
    final categories = ref.watch(categoriesProvider);

    // A failed load falls through to the list, which has the error state and Retry.
    final globe = _showGlobe && !categories.hasError;

    return Scaffold(
      appBar: ChummeSearchAppBar(
        title: 'Circles',
        searchHint: 'Search circles...',
        onSearchChanged: (q) => setState(() => _query = q),
      ),
      body: Stack(
        children: [
          if (globe)
            CirclesGlobe(categories: categories.value ?? const [], query: _query, onOpen: _open)
          else
            CircleListView<RoomCategory>(
              items: categories,
              query: _query,
              matches: (category, q) => category.matches(q),
              onRefresh: () => ref.refresh(categoriesProvider.future),
              errorTitle: 'Unable to load circles',
              emptyIcon: PhosphorIconsRegular.planet,
              emptyTitle: 'No circles yet',
              emptySubtitle: 'Circles show up here as soon as someone starts one.',
              itemBuilder: (context, category, index) => CircleRow(
                name: category.name,
                membersCount: category.membersCount,
                color: circleColor(category, index),
                imageUrl: category.imageUrl,
                emojiIcon: category.emojiIcon,
                fallbackEmoji: '🌍',
                tag: category.tags.firstOrNull,
                onPressed: () => _open(category),
              ),
            ),
          if (_globeAvailable)
            Positioned(
              top: 12,
              right: 12,
              child: IconButton.filledTonal(
                tooltip: _showGlobe ? 'Show list' : 'Show globe',
                icon: Icon(_showGlobe ? PhosphorIconsBold.list : PhosphorIconsBold.globe),
                onPressed: () => setState(() => _showGlobe = !_showGlobe),
              ),
            ),
        ],
      ),
    );
  }
}
