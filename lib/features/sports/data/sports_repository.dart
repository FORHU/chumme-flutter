import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import 'sport_message.dart';
import 'sport_models.dart';
import 'sports_dummy_data.dart';
import 'sport_engagement.dart';

final sportsRepositoryProvider = Provider((ref) => SportsRepository(ref.watch(dioProvider)));

/// `GET /api/v1/sports/*`. Port of RN `services/api/sports.service.ts`.
class SportsRepository {
  SportsRepository(this._dio);

  final Dio _dio;

  /// Fixtures inside a window. The window is sent as instants because the day
  /// boundary is the device's question: the server can't know its timezone,
  /// so callers pass their own local start/end of day.
  Future<List<SportFixture>> fixtures({
    DateTime? from,
    DateTime? to,
    String? leagueId,
    String? teamId,
    int? limit,
    bool followedOnly = false,
  }) async {
    if (sportsDummyEnabled) {
      return dummyFixtures()
          .where(
            (f) =>
                (leagueId == null || f.league?.id == leagueId) &&
                (from == null || !f.gameDate.isBefore(from)) &&
                (to == null || f.gameDate.isBefore(to)),
          )
          .toList();
    }
    final res = await guardApi(
      () => _dio.get<Object?>(
        '/api/v1/sports/fixtures',
        queryParameters: {
          if (from != null) 'from': from.toUtc().toIso8601String(),
          if (to != null) 'to': to.toUtc().toIso8601String(),
          'leagueId': ?leagueId,
          'teamId': ?teamId,
          'limit': ?limit,
          if (followedOnly) 'followedOnly': true,
        },
      ),
    );
    final body = res.data;
    return unwrapList(body is Map ? body['items'] : body).map(SportFixture.fromJson).toList();
  }

  Future<List<SportLeague>> leagues() async {
    if (sportsDummyEnabled) return dummyLeagues;
    final res = await guardApi(() => _dio.get<Object?>('/api/v1/sports/leagues'));
    return unwrapList(unwrapData(res.data)).map(SportLeague.fromJson).toList();
  }

  Future<List<SportTeam>> followedTeams() async {
    final response = await guardApi(() => _dio.get<Object?>('/api/v1/sports/following'));
    return unwrapList(unwrapObject(response.data)['teams']).map(SportTeam.fromJson).toList();
  }

  Future<List<SportTeam>> teams(String leagueId) async {
    final response = await guardApi(
      () => _dio.get<Object?>('/api/v1/sports/leagues/$leagueId/teams'),
    );
    return unwrapList(unwrapData(response.data)).map(SportTeam.fromJson).toList();
  }

  Future<void> followTeam(String teamId, {required bool follow}) async {
    await guardApi(
      () => follow
          ? _dio.put<Object?>('/api/v1/sports/teams/$teamId/follow')
          : _dio.delete<Object?>('/api/v1/sports/teams/$teamId/follow'),
    );
  }

  Future<SportEngagement> engagement(String eventId) async {
    final response = await guardApi(
      () => _dio.get<Object?>('/api/v1/sports/fixtures/$eventId/engagement'),
    );
    return SportEngagement.fromJson(unwrapObject(response.data));
  }

  Future<SportEngagement> predict(String eventId, String choice) async {
    final response = await guardApi(
      () => _dio.put<Object?>(
        '/api/v1/sports/fixtures/$eventId/prediction',
        data: {'choice': choice},
      ),
    );
    return SportEngagement.fromJson(unwrapObject(response.data));
  }

  Future<SportEngagement> remind(String eventId, int minutesBefore) async {
    final response = await guardApi(
      () => _dio.put<Object?>(
        '/api/v1/sports/fixtures/$eventId/reminder',
        data: {'minutesBefore': minutesBefore},
      ),
    );
    return SportEngagement.fromJson(unwrapObject(response.data));
  }

  Future<void> cancelReminder(String eventId) async {
    await guardApi(() => _dio.delete<Object?>('/api/v1/sports/fixtures/$eventId/reminder'));
  }

  /// A match room's history, newest first; [before] pages further back.
  Future<SportMessagePage> matchMessages(String eventId, {int? limit, String? before}) async {
    final res = await guardApi(
      () => _dio.get<Object?>(
        '/api/v1/sports/fixtures/$eventId/messages',
        queryParameters: {'limit': ?limit, 'before': ?before},
      ),
    );
    final body = res.data is Map ? res.data! as Map : const {};
    return (
      items: unwrapList(body['items']).map(SportMessage.fromJson).toList(),
      hasMore: body['hasMore'] == true,
      nextCursor: body['nextCursor']?.toString(),
    );
  }
}
