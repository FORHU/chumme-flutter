import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
import '../../../core/auth/auth_session.dart';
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
    _ref.read(focusedCircleProvider.notifier).set(null);
    _ref
      ..invalidate(circleOverviewProvider)
      ..invalidate(circleViewportProvider)
      ..invalidate(categoriesProvider)
      ..invalidate(subcategoriesProvider);
  }

  Future<RoomCategory> createCircle(NewCircle circle) async {
    final created = await _repo.createCategory(circle);
    _refresh();
    return created;
  }

  /// Deletes an owned Circle, first removing its rooms when needed.
  ///
  /// The server refuses a Circle that has any room at all, including the room
  /// [chatRoomFor] creates the first time the Circle is opened. The API's bulk
  /// room delete is the only way through rooms that still have members, and it
  /// does not check ownership, so this never uses it for someone else's Circle.
  Future<void> deleteCircle(RoomCategory circle) async {
    try {
      await _repo.deleteCategory(circle.id);
    } on ApiException catch (error) {
      if (!_blockedByRooms(error) || !_isOwnedByMe(circle)) rethrow;
      final rooms = await _repo.subcategories(circle.id);
      if (rooms.isNotEmpty) {
        await _repo.bulkDeleteSubcategories(circle.id, [for (final room in rooms) room.id]);
      }
      await _repo.deleteCategory(circle.id);
    }
    _refresh();
  }

  bool _isOwnedByMe(RoomCategory circle) => circle.isOwnedBy(_ref.read(currentUserProvider)?.id);

  static bool _blockedByRooms(ApiException error) =>
      error.statusCode == 400 && error.message.toLowerCase().contains('subcategor');

  /// Unlocks a private Circle with its code; the refreshed list then says the
  /// user has access.
  Future<void> joinCircle(String id, String code) async {
    await _repo.joinCategory(id, code);
    _refresh();
  }

  Future<void> grantAccess(String circleId, String username) async {
    await _repo.grantCategoryAccess(circleId, username);
    _ref.invalidate(circleGuestsProvider(circleId));
  }

  Future<void> revokeAccess(String circleId, String userId) async {
    await _repo.revokeCategoryAccess(circleId, userId);
    _ref.invalidate(circleGuestsProvider(circleId));
  }

  /// The room that holds a Circle's chat. Circles don't list their rooms, so
  /// this picks one: a live room first, else the busiest. A Circle without
  /// any gets one named after it.
  Future<RoomSubCategory> chatRoomFor(RoomCategory circle) async {
    var rooms = await _repo.subcategories(circle.id);
    if (rooms.isEmpty) {
      final ownerId = _ref.read(currentUserProvider)?.id;
      if (ownerId == null) throw StateError('Not signed in');
      await _repo.createSubcategory(
        NewRoom(
          name: circle.name,
          circleId: circle.id,
          ownerId: ownerId,
          theme: colorThemes.firstWhere(
            (t) => t.primary.toLowerCase() == circle.colorHex?.toLowerCase(),
            orElse: () => colorThemes.firstWhere((t) => t.id == defaultColorTheme),
          ),
        ),
      );
      _refresh();
      rooms = await _repo.subcategories(circle.id);
      if (rooms.isEmpty) throw StateError('Room not created');
    }
    return rooms.reduce(
      (a, b) => (b.isLive && !a.isLive) || (b.isLive == a.isLive && b.membersCount > a.membersCount)
          ? b
          : a,
    );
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
        message: errorMessage(e, fallback: fallbackMessage),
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
        'Are you sure you want to delete "${circle.name}"? Its chat rooms will also be '
        'removed for everyone. This action cannot be undone.',
    confirmLabel: 'Delete',
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  await runCircleAction(
    context,
    () => ref.read(circleActionsProvider).deleteCircle(circle),
    failedTitle: 'Couldn’t delete',
    fallbackMessage: 'Please try again.',
  );
}
