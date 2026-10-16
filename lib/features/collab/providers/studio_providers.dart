import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/studio_repository.dart';

/// Who's in a room. Refetched each time a room screen opens, as RN does on
/// focus.
final studioMembersProvider = FutureProvider.autoDispose.family<List<StudioMember>, String>(
  (ref, studioId) => ref.watch(studioRepositoryProvider).members(studioId),
  // Offline, retrying would hold the screen on its fallback for ~40s.
  retry: (retryCount, error) => null,
);

/// The open Crowdsinging rooms in the Room Browser. Invalidated on pull to
/// refresh, when a room closes, and when the screen is back in front.
final studiosProvider = FutureProvider.autoDispose<List<Studio>>(
  (ref) => ref.watch(studioRepositoryProvider).studios(),
  retry: (retryCount, error) => null,
);
