import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/env.dart';
import '../../../core/api/external_http.dart';
import '../../../core/api/json.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/logging/logger.dart';
import 'klipy_item.dart';

export 'klipy_item.dart';

/// A page of results. [hasNext] decides whether the grid asks for more.
typedef KlipyPage = ({List<KlipyItem> items, bool hasNext});

class KlipyException implements Exception {
  const KlipyException(this.message);
  final String message;
  @override
  String toString() => message;
}

final klipyRepositoryProvider = Provider<KlipyRepository>(
  (ref) => KlipyRepository(
    ref.watch(externalDioProvider),
    appKey: Env.klipyAppKey,
    customerId: () => ref.read(currentUserProvider)?.id,
  ),
);

/// KLIPY's GIF and sticker API, called straight from the device as KLIPY
/// requires (no proxying through chumme-api).
class KlipyRepository {
  KlipyRepository(this._dio, {required this.appKey, required this.customerId});

  final Dio _dio;
  final String appKey;

  /// The signed-in user's id: KLIPY's `customer_id`, a stable opaque id it
  /// uses for recents and personalisation.
  final String? Function() customerId;

  static const _base = 'https://api.klipy.com/api/v1';
  static const perPage = 24;

  /// Fan rooms have teenagers in them: KLIPY's "medium" is roughly PG-13.
  static const contentFilter = 'medium';

  bool get isEnabled => appKey.trim().isNotEmpty;

  /// Trending when [query] is blank, otherwise a search. Results are kept in
  /// KLIPY's order, as their rules require.
  Future<KlipyPage> browse(KlipyKind kind, {String query = '', int page = 1}) async {
    final q = query.trim();
    final endpoint = q.isEmpty ? 'trending' : 'search';
    final json = await _get('${kind.path}/$endpoint', {
      if (q.isNotEmpty) 'q': q,
      'page': page,
      'per_page': perPage,
      'content_filter': contentFilter,
      'format_filter': 'webp,gif',
      'customer_id': ?customerId(),
    });
    final data = json['data'];
    final list = data is Map ? data['data'] : data;
    final items = [
      if (list is List)
        for (final raw in list.whereType<Map<Object?, Object?>>())
          ?KlipyItem.fromJson(Map<String, dynamic>.from(raw), kind),
    ];
    final hasNext = data is Map && data['has_next'] == true;
    return (items: items, hasNext: hasNext);
  }

  /// Tells KLIPY an item was sent, which tunes the user's results. Best
  /// effort: a failure never blocks the message.
  Future<void> registerShare(KlipyItem item, {String query = ''}) async {
    if (!isEnabled) return;
    try {
      await _dio.post<Object?>(
        '$_base/$appKey/${item.kind.path}/share/${Uri.encodeComponent(item.slug)}',
        data: {
          'customer_id': ?customerId(),
          if (query.trim().isNotEmpty) 'q': query.trim(),
        },
      );
    } catch (e) {
      Log.debug('[Klipy] share trigger failed: $e');
    }
  }

  Future<Json> _get(String path, Map<String, Object?> query) async {
    if (!isEnabled) throw const KlipyException('GIFs aren’t set up in this build.');
    final Response<Object?> res;
    try {
      res = await _dio.get<Object?>('$_base/$appKey/$path', queryParameters: query);
    } on DioException catch (e) {
      Log.warn('[Klipy] $path failed: ${e.type}');
      throw const KlipyException('Couldn’t reach KLIPY. Check your connection.');
    }
    final body = res.data;
    if ((res.statusCode ?? 0) >= 400 || body is! Map) {
      Log.warn('[Klipy] $path returned ${res.statusCode}');
      throw const KlipyException('KLIPY isn’t answering right now. Try again in a bit.');
    }
    return Map<String, dynamic>.from(body);
  }
}
