import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/auth_session.dart';
import '../data/community_growth_repository.dart';

final communityHomeProvider = FutureProvider.autoDispose.family<Json, String>((ref, id) {
  ref.watch(currentUserProvider.select((user) => user?.id));
  final timer = Timer(const Duration(seconds: 30), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return ref.watch(communityGrowthRepositoryProvider).home(id);
}, retry: (_, _) => null);

final communityInviteProvider = FutureProvider.autoDispose.family<Json, String>((ref, token) {
  ref.watch(currentUserProvider.select((user) => user?.id));
  return ref.watch(communityGrowthRepositoryProvider).preview(token);
}, retry: (_, _) => null);

final communityThreadProvider = FutureProvider.autoDispose
    .family<CommunityThread, ({String circleId, String discussionId})>((ref, key) async {
      ref.watch(currentUserProvider.select((user) => user?.id));
      final timer = Timer(const Duration(seconds: 15), ref.invalidateSelf);
      ref.onDispose(timer.cancel);
      return CommunityThread(
        await ref.watch(communityGrowthRepositoryProvider).thread(key.circleId, key.discussionId),
      );
    }, retry: (_, _) => null);
