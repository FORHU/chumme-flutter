import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/color_utils.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/room_category.dart';
import '../providers/circle_actions.dart';
import '../providers/circles_providers.dart';
import '../widgets/circle_form/create_room_sheet.dart';
import '../widgets/circle_list_view.dart';
import '../widgets/circle_row.dart';

/// The rooms in one Circle; tapping one opens its chat. Port of RN
/// `app/(tabs)/community/subcategory.tsx`, with the rows and description of
/// the globe callout (`DetailBody`) that replaced it in RN.
///
/// + starts a room; long-pressing one deletes it (the server decides who may).
class SubcategoryScreen extends ConsumerStatefulWidget {
  const SubcategoryScreen({super.key, required this.categoryId, required this.categoryName});

  final String categoryId;
  final String categoryName;

  @override
  ConsumerState<SubcategoryScreen> createState() => _SubcategoryScreenState();
}

class _SubcategoryScreenState extends ConsumerState<SubcategoryScreen> {
  String _query = '';
  final _search = GlobalKey<ChummeSearchAppBarState>();

  @override
  Widget build(BuildContext context) {
    ref.watch(circleLiveUpdatesProvider);
    final provider = subcategoriesProvider(widget.categoryId);
    final rooms = ref.watch(provider);

    // The Circle itself, if the Circles list has it: its description, and its
    // colour as the fallback for rooms without a theme (as RN's callout does).
    final categories = ref.watch(categoriesProvider).value ?? const <RoomCategory>[];
    final index = categories.indexWhere((c) => c.id == widget.categoryId);
    final category = index == -1 ? null : categories[index];
    final parentColor = category == null
        ? context.chumme.colors.brandPrimary
        : circleColor(category, index);
    final description = category?.description;

    return Scaffold(
      appBar: ChummeSearchAppBar(
        key: _search,
        title: widget.categoryName.isEmpty ? 'Circles' : widget.categoryName,
        searchHint: 'Search sub-categories...',
        onSearchChanged: (q) => setState(() => _query = q),
        actions: [
          IconButton(
            tooltip: 'Create subcategory',
            onPressed: () => showCreateRoomSheet(context, circleId: widget.categoryId),
            icon: const Icon(PhosphorIconsRegular.plus),
          ),
        ],
      ),
      body: CircleListView<RoomSubCategory>(
        items: rooms,
        query: _query,
        onClearSearch: () => _search.currentState?.clear(),
        matches: (room, q) => room.matches(q),
        onRefresh: () => ref.refresh(provider.future),
        errorTitle: 'Unable to load sub-categories',
        emptyIcon: PhosphorIconsRegular.chatsCircle,
        emptyTitle: 'No circles here yet',
        emptySubtitle: 'Tap + to start the first one.',
        header: description == null || description.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.fromLTRB(
                  ChummeSpace.s5,
                  ChummeSpace.s4,
                  ChummeSpace.s5,
                  0,
                ),
                child: Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: context.chumme.colors.textSecondary),
                ),
              ),
        itemBuilder: (context, room, _) => CircleRow(
          name: room.name,
          membersCount: room.membersCount,
          color: parseHexColor(room.colorHex) ?? parentColor,
          imageUrl: room.imageUrl,
          emojiIcon: room.emojiIcon,
          fallbackEmoji: '🎤',
          isLive: room.isLive,
          onLongPress: () => confirmDeleteRoom(context, ref, room),
          longPressHint: 'Delete',
          // Entering is the join: the chat room joins over REST, then the socket.
          onPressed: () => context.push(
            Routes.chatRoomLocation(
              roomId: room.id,
              roomName: room.name,
              liveVideoId: room.isLive ? room.activeVideoId : null,
            ),
          ),
        ),
      ),
    );
  }
}
