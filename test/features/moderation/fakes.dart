import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/features/moderation/data/moderation_models.dart';
import 'package:chumme/features/moderation/data/moderation_repository.dart';
import 'package:chumme/features/profile/data/profile_models.dart';
import 'package:chumme/features/profile/data/profile_repository.dart';
import 'package:dio/dio.dart';

ApiException apiError(String message, {int? status}) =>
    ApiException(message: message, kind: ApiErrorKind.server, statusCode: status);

/// In-memory [ModerationRepository]. Records calls in [calls].
class FakeModerationRepository extends ModerationRepository {
  FakeModerationRepository({List<BlockedUser>? blocked}) : blocked = [...?blocked], super(Dio());

  final List<BlockedUser> blocked;
  final calls = <String>[];

  /// Set to make the next calls fail.
  ApiException? failWith;

  @override
  Future<void> submitReport({
    required ReportTargetType targetType,
    required String targetId,
    required ReportReason reason,
    String? details,
  }) async {
    calls.add('report ${targetType.name} $targetId ${reason.wire} ${details?.trim() ?? ''}'.trim());
    if (failWith != null) throw failWith!;
  }

  @override
  Future<void> block(String userId) async {
    calls.add('block $userId');
    if (failWith != null) throw failWith!;
    blocked.insert(0, BlockedUser(id: userId, username: userId));
  }

  @override
  Future<void> unblock(String userId) async {
    calls.add('unblock $userId');
    if (failWith != null) throw failWith!;
    blocked.removeWhere((u) => u.id == userId);
  }

  @override
  Future<List<BlockedUser>> blockedUsers() async {
    calls.add('blocked');
    if (failWith != null) throw failWith!;
    return [...blocked];
  }
}

/// In-memory [ProfileRepository].
class FakeProfileRepository extends ProfileRepository {
  FakeProfileRepository({this.users = const {}, this.pages = const {}}) : super(Dio());

  final Map<String, PublicProfile> users;

  /// Pages per user id.
  final Map<String, List<PostPage>> pages;

  @override
  Future<PublicProfile> user(String userId) async =>
      users[userId] ?? (throw apiError('User not found', status: 404));

  @override
  Future<PostPage> posts(String userId, {int page = 0, int limit = 20}) async {
    final userPages = pages[userId] ?? const [];
    return page < userPages.length
        ? userPages[page]
        : PostPage(posts: const [], page: page, hasMore: false);
  }
}
