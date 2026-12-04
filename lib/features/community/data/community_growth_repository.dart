import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import 'room_message.dart';

final communityGrowthRepositoryProvider = Provider(
  (ref) => CommunityGrowthRepository(ref.watch(dioProvider)),
);

class CommunityGrowthRepository {
  CommunityGrowthRepository(this.dio);
  final Dio dio;
  static const base = '/api/v1/community';

  Future<Object?> request(String method, String path, {Json? data, Json? query}) async {
    final response = await guardApi(
      () => dio.request<Object?>(
        '$base$path',
        data: data,
        queryParameters: query,
        options: Options(method: method),
      ),
    );
    return response.data;
  }

  Future<Json> home(String id, {String? inviteToken}) async =>
      unwrapObject(await request('GET', '/circles/$id', query: {'inviteToken': ?inviteToken}));
  Future<Json> preview(String token) async => unwrapObject(await request('GET', '/invites/$token'));
  Future<Json> join(String id, Json data) async =>
      unwrapObject(await request('POST', '/circles/$id/join', data: data));
  Future<void> settings(String id, Json data) async {
    await request('PUT', '/circles/$id/settings', data: data);
  }

  Future<List<Json>> invites(String id) async =>
      unwrapList(await request('GET', '/circles/$id/invites'));
  Future<Json> createInvite(String id, Json data) async =>
      unwrapObject(await request('POST', '/circles/$id/invites', data: data));
  Future<void> revokeInvite(String id, String inviteId) async {
    await request('DELETE', '/circles/$id/invites/$inviteId');
  }

  Future<List<Json>> requests(String id) async =>
      unwrapList(await request('GET', '/circles/$id/requests'));
  Future<void> review(String id, String requestId, bool approve) async {
    await request('PUT', '/circles/$id/requests/$requestId', data: {'approve': approve});
  }

  Future<Json> saveDiscussion(String id, Json data, {String? discussionId}) async => unwrapObject(
    await request(
      discussionId == null ? 'POST' : 'PUT',
      '/circles/$id/discussions${discussionId == null ? '' : '/$discussionId'}',
      data: data,
    ),
  );
  Future<void> publish(String id, String discussionId) async {
    await request('POST', '/circles/$id/discussions/$discussionId/publish');
  }

  Future<void> archive(String id, String discussionId) async {
    await request('POST', '/circles/$id/discussions/$discussionId/archive');
  }

  Future<Json> thread(String id, String discussionId, {String? before}) async => unwrapObject(
    await request(
      'GET',
      '/circles/$id/discussions/$discussionId/thread',
      query: {'before': ?before},
    ),
  );
  Future<void> reply(
    String id,
    String discussionId, {
    required String fileId,
    required int duration,
    required List<double> waveform,
  }) async {
    await request(
      'POST',
      '/circles/$id/discussions/$discussionId/replies',
      data: {'fileId': fileId, 'duration': duration, 'waveform': waveform},
    );
  }

  Future<void> createEvent(String id, Json data) async {
    await request('POST', '/circles/$id/events', data: data);
  }

  Future<void> cancelEvent(String id, String eventId) async {
    await request('DELETE', '/circles/$id/events/$eventId');
  }

  Future<void> rsvp(String id, String eventId, bool going) async {
    await request('PUT', '/circles/$id/events/$eventId/rsvp', data: {'going': going});
  }

  Future<Json> metrics(String id) async =>
      unwrapObject(await request('GET', '/circles/$id/metrics'));
  Future<String> startTikTok(String id) async =>
      unwrapObject(await request('POST', '/circles/$id/tiktok/start'))['url'] as String;
  Future<Json> syncTikTok({String? pageToken}) async =>
      unwrapObject(await request('POST', '/tiktok/sync', data: {'pageToken': ?pageToken}));
  Future<List<Json>> searchClips(String query, String platform) async => unwrapList(
    unwrapObject(
      await request('GET', '/clips', query: {'query': query, 'platform': platform}),
    )['items'],
  );
  Future<Json> importClip(String url) async =>
      unwrapObject(await request('POST', '/clips/import', data: {'url': url}));
}

class CommunityThread {
  CommunityThread(Json json)
    : discussion = unwrapObject(json['discussion']),
      messages = unwrapList(json['messages']).map(RoomMessage.fromJson).toList(),
      hasMore = json['hasMore'] == true,
      nextCursor = json['nextCursor'] as String?;
  final Json discussion;
  final List<RoomMessage> messages;
  final bool hasMore;
  final String? nextCursor;
}
