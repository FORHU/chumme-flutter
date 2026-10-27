import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import 'sport_message.dart';
import 'sport_models.dart';
import 'sports_dummy_data.dart';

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
