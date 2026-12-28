import 'dart:async';

import 'package:chumme/features/community/data/chumme_assistant.dart';
import 'package:chumme/features/community/data/circle_drafts.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/message_translation.dart';
import 'package:chumme/features/community/data/room_category.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:dio/dio.dart';

/// In-memory [CommunityRepository]. Records calls in [calls]; each answer can
/// be swapped per test.
///
/// In a widget test, build this inside the test body, not in `setUp`: a
/// [history] completer made outside the test's fake-async zone resumes its
/// awaiters on the real event loop, which `tester.pump` doesn't run.
class FakeRepository extends CommunityRepository {
  FakeRepository() : super(Dio());

  List<RoomMessage> pins = [];

  @override
  Future<List<RoomMessage>> pinnedMessages(String roomId) async => pins;

  final calls = <String>[];
  Completer<List<RoomMessage>> history = Completer();
  Future<List<RoomCategory>> Function() onCategories = () async => const [];
  Future<List<RoomCategory>> Function(String query)? onCategorySearch;
  Future<List<RoomCategory>> Function(
    ({double west, double south, double east, double north}) bounds,
  )?
  onCategoryBounds;
  Future<List<RoomSubCategory>> Function(String categoryId) onSubcategories = (_) async => const [];
  Future<List<RoomMessage>> Function(String parentId) onThread = (_) async => const [];
  Future<MessageTranslation> Function(String messageId, String language) onTranslate =
      (id, language) async =>
          MessageTranslation(messageId: id, targetLanguage: language, translation: '[$language]');
  Future<void> Function(String messageId) onDeleteMessage = (_) async {};
  Future<void> Function(String categoryId, List<String> roomIds) onBulkDeleteSubcategories = (
    _,
    _,
  ) async {};

  @override
  Future<List<RoomCategory>> categories({
    int limit = 1000,
    String? search,
    String? country,
    String? after,
    ({double west, double south, double east, double north})? bounds,
  }) {
    calls.add('categories');
    if (search != null && onCategorySearch != null) return onCategorySearch!(search);
    if (bounds != null && onCategoryBounds != null) return onCategoryBounds!(bounds);
    return onCategories();
  }

  @override
  Future<List<RoomSubCategory>> subcategories(String categoryId) {
    calls.add('subcategories $categoryId');
    return onSubcategories(categoryId);
  }

  @override
  Future<void> joinRoom(String roomId) async => calls.add('join $roomId');

  @override
  Future<List<RoomMessage>> roomMessages(
    String roomId, {
    int page = 0,
    int limit = 50,
    String? parentMessageId,
  }) {
    calls.add('messages $roomId');
    return history.future;
  }

  @override
  Future<List<RoomMessage>> threadReplies(String roomId, String parentMessageId) {
    calls.add('thread $parentMessageId');
    return onThread(parentMessageId);
  }

  @override
  Future<MessageTranslation> translateMessage(String messageId, String targetLanguage) {
    calls.add('translate $messageId $targetLanguage');
    return onTranslate(messageId, targetLanguage);
  }

  @override
  Future<void> deleteMessage(String messageId) async {
    calls.add('delete message $messageId');
    await onDeleteMessage(messageId);
  }

  /// Answers [updateAssistant]; throw from it to refuse.
  Future<ChummeRoomSettings> Function({bool? enabled, String? note}) onUpdateAssistant = ({
    bool? enabled,
    String? note,
  }) async => ChummeRoomSettings(enabled: enabled ?? true, canEdit: true, note: note);

  @override
  Future<ChummeRoomSettings> updateAssistant(String roomId, {bool? enabled, String? note}) {
    calls.add('assistant $roomId enabled=$enabled note=$note');
    return onUpdateAssistant(enabled: enabled, note: note);
  }

  /// Answers the create/delete/leave calls; throw from it to refuse.
  Future<void> Function(String call) onChange = (_) async {};

  @override
  Future<RoomCategory> createCategory(NewCircle circle) async {
    calls.add('create circle ${circle.name} ${circle.country}');
    await onChange('create circle');
    return RoomCategory(id: 'new-circle', name: circle.name);
  }

  @override
  Future<void> deleteCategory(String id) async {
    calls.add('delete circle $id');
    await onChange('delete circle');
  }

  @override
  Future<void> bulkDeleteSubcategories(String categoryId, List<String> roomIds) async {
    calls.add('bulk delete rooms $categoryId ${roomIds.join(',')}');
    await onBulkDeleteSubcategories(categoryId, roomIds);
  }

  @override
  Future<void> createSubcategory(NewRoom room) async {
    calls.add('create room ${room.name} in ${room.circleId}');
    await onChange('create room');
  }

  @override
  Future<void> deleteSubcategory(String id) async {
    calls.add('delete room $id');
    await onChange('delete room');
  }

  @override
  Future<void> leaveRoom(String roomId) async {
    calls.add('leave $roomId');
    await onChange('leave');
  }
}
