import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/community_repository.dart';
import '../data/room_message.dart';

/// The replies under one message, fetched when its thread opens.
///
/// Fetched on open rather than kept with the room: a room can carry hundreds
/// of threads, and prefetching them all for a tap that usually never comes
/// costs far more than the one request it saves (RN `ThreadModal`).
final threadRepliesProvider = FutureProvider.autoDispose
    .family<List<RoomMessage>, ({String roomId, String parentId})>(
      (ref, args) =>
          ref.watch(communityRepositoryProvider).threadReplies(args.roomId, args.parentId),
    );
