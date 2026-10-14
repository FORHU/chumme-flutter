import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../data/room_category.dart';
import '../providers/circles_providers.dart';
import '../widgets/circle_list_view.dart';
import '../widgets/circle_row.dart';
import '../widgets/community_app_bar.dart';

/// The Circles tab, as a list. Port of RN `app/(tabs)/community/index.tsx`
/// without the globe, which comes in a later sprint. Tapping a Circle opens its
/// rooms, the step RN's globe callout does in place.
///
/// Not ported yet: creating and deleting Circles (the + button, long press).
class CirclesScreen extends ConsumerStatefulWidget {
  const CirclesScreen({super.key});

  @override
  ConsumerState<CirclesScreen> createState() => _CirclesScreenState();
}

class _CirclesScreenState extends ConsumerState<CirclesScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    ref.watch(circleLiveUpdatesProvider);
    final categories = ref.watch(categoriesProvider);

    return Scaffold(
      appBar: CommunityAppBar(
        title: 'Circles',
        searchHint: 'Search circles...',
        onSearchChanged: (q) => setState(() => _query = q),
      ),
      body: CircleListView<RoomCategory>(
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
          onPressed: () => context.push(
            Routes.subcategoryLocation(categoryId: category.id, categoryName: category.name),
          ),
        ),
      ),
    );
  }
}
