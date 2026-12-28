import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/api/json.dart';
import 'chumme_assistant.dart';
import 'circle_access.dart';
import 'circle_drafts.dart';
import 'message_translation.dart';
import 'room_category.dart';
import 'room_message.dart';

final communityRepositoryProvider = Provider((ref) => CommunityRepository(ref.watch(dioProvider)));

/// Circle REST calls. RN `services/api/community.service.ts`.
class CommunityRepository {
  CommunityRepository(this._dio);

  final Dio _dio;

  /// Bounded discovery; local searches and map windows query the full catalogue.
  Future<List<RoomCategory>> categories({
    int limit = 1000,
    String? search,
    String? country,
    String? after,
    ({double west, double south, double east, double north})? bounds,
  }) async {
    final res = await guardApi(
      () => _dio.get<Object?>(
        '/api/v1/chumme-categories',
        queryParameters: {
          'limit': limit,
          if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
          'country': ?country,
          'after': ?after,
          if (bounds != null)
            'bounds': '${bounds.west},${bounds.south},${bounds.east},${bounds.north}',
        },
      ),
    );
    return parseCategories(res.data);
  }

  /// `GET /api/v1/chumme-subcategories/category/:categoryId`: the rooms in a
  /// Circle.
  ///
  /// RN returns an empty list on any failure, which shows a broken request as
  /// "no circles here yet". This throws, so the screen can offer a retry.
  Future<List<RoomSubCategory>> subcategories(String categoryId) async {
    // Same guard as RN: ids are UUIDs, so anything else can't match a Circle.
    if (!_uuid.hasMatch(categoryId)) return const [];
    final res = await guardApi(
      () => _dio.get<Object?>('/api/v1/chumme-subcategories/category/$categoryId'),
    );
    return parseSubcategories(res.data);
  }

  /// `POST /api/v1/chumme-categories/create`: a new Circle. Returns it so the
  /// globe can fly to it.
  Future<RoomCategory> createCategory(NewCircle circle) async {
    final res = await guardApi(
      () => _dio.post<Object?>('/api/v1/chumme-categories/create', data: circle.toJson()),
    );
    final body = unwrapData(res.data);
    return RoomCategory.fromJson(unwrapObject(body is Map ? body['category'] : body));
  }

  /// `DELETE /api/v1/chumme-categories/:id`. The server refuses Circles that
  /// still have rooms, and anyone who isn't allowed; its message says which.
  Future<void> deleteCategory(String id) async {
    await guardApi(() => _dio.delete<Object?>('/api/v1/chumme-categories/$id'));
  }

  /// `POST /api/v1/chumme-categories/:categoryId/subcategories/bulk-delete`:
  /// soft-deletes every room in [roomIds].
  ///
  /// This is the only way to empty a Circle whose rooms still have members.
  /// The API does not check the caller owns the Circle, so only call it for an
  /// owned Circle, after the destructive confirmation.
  Future<void> bulkDeleteSubcategories(String categoryId, List<String> roomIds) async {
    await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/chumme-categories/$categoryId/subcategories/bulk-delete',
        data: {'ids': roomIds},
      ),
    );
  }

  /// `POST /api/v1/chumme-categories/:id/join`: unlocks a private Circle with
  /// its code. The server refuses a wrong one (403) with a message that says
  /// so.
  Future<void> joinCategory(String id, String code) async {
    await guardApi(
      () => _dio.post<Object?>('/api/v1/chumme-categories/$id/join', data: {'keyPassword': code}),
    );
  }

  /// `GET /api/v1/chumme-categories/:id/access`: who the owner let into a
  /// personal Circle. `{ users: [...] }`, also `{ data }` or a bare list.
  Future<List<CircleGuest>> categoryAccess(String id) async {
    final res = await guardApi(() => _dio.get<Object?>('/api/v1/chumme-categories/$id/access'));
    final value = unwrapData(res.data);
    final list = value is Map ? value['users'] : value;
    return unwrapList(list).map(CircleGuest.fromJson).toList();
  }

  /// `POST /api/v1/chumme-categories/:id/access`: lets [username] into a
  /// personal Circle. Owner only; the server says when there's no such user.
  Future<void> grantCategoryAccess(String id, String username) async {
    await guardApi(
      () =>
          _dio.post<Object?>('/api/v1/chumme-categories/$id/access', data: {'username': username}),
    );
  }

  /// `DELETE /api/v1/chumme-categories/:id/access/:userId`. Owner only.
  Future<void> revokeCategoryAccess(String id, String userId) async {
    await guardApi(() => _dio.delete<Object?>('/api/v1/chumme-categories/$id/access/$userId'));
  }

  /// `POST /api/v1/chumme-subcategories/create`: a new room in a Circle.
  Future<void> createSubcategory(NewRoom room) async {
    await guardApi(
      () => _dio.post<Object?>('/api/v1/chumme-subcategories/create', data: room.toJson()),
    );
  }

  /// `DELETE /api/v1/chumme-subcategories/:id`. Refused while it has members.
  Future<void> deleteSubcategory(String id) async {
    await guardApi(() => _dio.delete<Object?>('/api/v1/chumme-subcategories/$id'));
  }

  /// `DELETE /api/v1/user-chat/leave/:roomId`: stops being a member.
  Future<void> leaveRoom(String roomId) async {
    await guardApi(() => _dio.delete<Object?>('/api/v1/user-chat/leave/$roomId'));
  }

  /// `POST /api/v1/user-chat/join/:roomId`: makes the user a member of the
  /// room. 409 means they already are, which is fine.
  Future<void> joinRoom(String roomId) async {
    try {
      await guardApi(() => _dio.post<Object?>('/api/v1/user-chat/join/$roomId'));
    } on ApiException catch (e) {
      if (e.statusCode != 409) rethrow;
    }
  }

  /// `GET /api/v1/room-messages/:roomId`, oldest first.
  ///
  /// Top-level messages only: the API filters on `parentMessageId: null`, so
  /// thread replies need [parentMessageId]. In the room's feed every
  /// top-level message is a post and its replies are its comments.
  Future<List<RoomMessage>> roomMessages(
    String roomId, {
    int page = 0,
    int limit = 50,
    String? parentMessageId,
  }) async {
    final res = await guardApi(
      () => _dio.get<Object?>(
        '/api/v1/room-messages/$roomId',
        queryParameters: {
          'page': page,
          'limit': limit,
          'parentMessageId': ?parentMessageId,
          // Cache-buster, same as RN: a cached page hides messages sent since.
          '_t': DateTime.now().millisecondsSinceEpoch,
        },
      ),
    );
    return parseRoomMessages(res.data);
  }

  /// The replies in one thread, oldest first. RN `ThreadModal`.
  ///
  /// RN asks for page 1 here and page 0 for the room; kept as is until the
  /// API's paging is checked against both.
  Future<List<RoomMessage>> threadReplies(String roomId, String parentMessageId) =>
      roomMessages(roomId, page: 1, parentMessageId: parentMessageId);

  /// `GET /api/v1/room-messages/:roomId/pins`: the room's pinned messages,
  /// newest pin first. Pinning itself goes over the socket.
  Future<List<RoomMessage>> pinnedMessages(String roomId) async {
    final res = await guardApi(() => _dio.get<Object?>('/api/v1/room-messages/$roomId/pins'));
    return unwrapList(res.data).map(RoomMessage.fromJson).toList();
  }

  /// `PATCH /api/v1/room-messages/:roomId/assistant`: turns Chumme on or off
  /// in a room and sets its note (null or "" clears it). Community Admin only.
  Future<ChummeRoomSettings> updateAssistant(String roomId, {bool? enabled, String? note}) async {
    final res = await guardApi(
      () => _dio.patch<Object?>(
        '/api/v1/room-messages/$roomId/assistant',
        data: {'enabled': ?enabled, 'note': ?note},
      ),
    );
    return ChummeRoomSettings.fromJson(unwrapData(res.data)) ?? ChummeRoomSettings.fallback;
  }

  /// `DELETE /api/v1/room-messages/:id`: removes one message. The server lets
  /// only its author do this. Replies aren't deleted with it: their parent id
  /// is set null, so they reappear as top-level messages on the next load.
  Future<void> deleteMessage(String messageId) async {
    await guardApi(() => _dio.delete<Object?>('/api/v1/room-messages/$messageId'));
  }

  /// `POST /api/v1/room-messages/:id/translate`: [messageId] in
  /// [targetLanguage] (a `chatLanguages` code). Text messages only; the server
  /// refuses voice notes and caches results, so a repeat is cheap.
  Future<MessageTranslation> translateMessage(String messageId, String targetLanguage) async {
    final res = await guardApi(
      () => _dio.post<Object?>(
        '/api/v1/room-messages/$messageId/translate',
        data: {'targetLanguage': targetLanguage},
      ),
    );
    return parseTranslation(res.data);
  }

  /// `{ success, data: MessageTranslation }`. A body without `data` means the
  /// request never reached a handler, most likely an API build without the
  /// route; the server's own messages are written for people, so they pass
  /// through.
  static MessageTranslation parseTranslation(Object? body) {
    final envelope = errorEnvelopeMessage(body);
    final data = body is Map ? body['data'] : null;
    if (envelope != null || data is! Map<String, dynamic>) {
      throw ApiException(
        message: envelope ?? 'Could not translate this message',
        kind: ApiErrorKind.server,
        data: body,
      );
    }
    return MessageTranslation.fromJson(data);
  }

  /// `{ categories: [...] }`, also accepting `{ data }` and a bare list.
  static List<RoomCategory> parseCategories(Object? body) {
    final value = unwrapData(body);
    final list = value is Map ? value['categories'] : value;
    return unwrapList(list).map(RoomCategory.fromJson).toList();
  }

  /// `{ subCategories: [...] }`, also accepting `{ data }` and a bare list.
  static List<RoomSubCategory> parseSubcategories(Object? body) {
    final value = unwrapData(body);
    final list = value is Map ? value['subCategories'] : value;
    return unwrapList(list).map(RoomSubCategory.fromJson).toList();
  }

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  /// `{ success, data: Message[], pagination }` → messages sorted oldest to
  /// newest, the order the list renders them in.
  static List<RoomMessage> parseRoomMessages(Object? body) =>
      unwrapList(body).map(RoomMessage.fromJson).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
}
