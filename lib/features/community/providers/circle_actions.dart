import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../ds/dialogs.dart';
import '../data/circle_drafts.dart';
import '../data/community_repository.dart';
import '../data/room_category.dart';
import 'circles_providers.dart';

final circleActionsProvider = Provider(CircleActions.new);

/// Everything that changes which Circles and rooms exist, or which the
/// person is in. Each refreshes the Circle lists after, so every screen agrees
/// (RN invalidates the `['community']` queries the same way).
class CircleActions {
  CircleActions(this._ref);

  final Ref _ref;

  CommunityRepository get _repo => _ref.read(communityRepositoryProvider);

  void _refresh() {
    _ref
      ..invalidate(categoriesProvider)
      ..invalidate(subcategoriesProvider);
  }

  Future<RoomCategory> createCircle(NewCircle circle) async {
    final created = await _repo.createCategory(circle);
    _refresh();
    return created;
  }

  Future<void> deleteCircle(String id) async {
    await _repo.deleteCategory(id);
    _refresh();
  }

  Future<void> createRoom(NewRoom room) async {
    await _repo.createSubcategory(room);
    _refresh();
  }

  Future<void> deleteRoom(String id) async {
    await _repo.deleteSubcategory(id);
    _refresh();
  }

  Future<void> leaveRoom(String roomId) async {
    await _repo.leaveRoom(roomId);
    _refresh();
  }
}

/// Runs [action] and shows its failure, with the server's own message when it
/// sent one (it explains refusals: not yours, still has rooms…). True when it
/// went through.
Future<bool> runCircleAction(
  BuildContext context,
  Future<void> Function() action, {
  required String failedTitle,
  required String fallbackMessage,
}) async {
  try {
    await action();
    return true;
  } catch (e) {
    if (context.mounted) {
      await showChummeNotice(
        context,
        title: failedTitle,
        message: e is ApiException && e.message.isNotEmpty ? e.message : fallbackMessage,
      );
    }
    return false;
  }
}

/// Long-press delete for a Circle (RN "Delete Category?").
Future<void> confirmDeleteCircle(BuildContext context, WidgetRef ref, RoomCategory circle) async {
  final ok = await showChummeConfirm(
    context,
    title: 'Delete Category?',
    message:
        'Are you sure you want to delete "${circle.name}"? '
        'All empty subcategories will also be removed.',
    confirmLabel: 'Delete',
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  await runCircleAction(
    context,
    () => ref.read(circleActionsProvider).deleteCircle(circle.id),
    failedTitle: 'Couldn’t delete',
    fallbackMessage: 'Please delete all subcategories first.',
  );
}

/// Long-press delete for a room (RN "Delete Sub-category?").
Future<void> confirmDeleteRoom(BuildContext context, WidgetRef ref, RoomSubCategory room) async {
  final ok = await showChummeConfirm(
    context,
    title: 'Delete Sub-category?',
    message: 'Are you sure you want to delete "${room.name}"? This action cannot be undone.',
    confirmLabel: 'Delete',
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  await runCircleAction(
    context,
    () => ref.read(circleActionsProvider).deleteRoom(room.id),
    failedTitle: 'Couldn’t delete',
    fallbackMessage: 'Please remove all members first.',
  );
}
