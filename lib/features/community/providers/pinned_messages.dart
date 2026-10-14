import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/room_message.dart';

/// Most pins a Circle holds at once. Past this the banner stops being a short
/// list of announcements and becomes a second, worse message list.
const maxPinnedMessages = 5;

class PinnedMessage {
  const PinnedMessage({required this.message, required this.pinnedAt});

  /// A snapshot. Messages can't be edited, so it can't go stale, and it keeps
  /// the banner working when the message is older than the loaded history.
  final RoomMessage message;
  final DateTime pinnedAt;
}

/// MOCK: pins live in memory only, as in RN `usePinnedMessages`.
///
/// There's no pin endpoint yet. Pins survive leaving and re-entering a Circle,
/// not an app restart, and nobody else in the room sees them. When the API
/// lands, swap this for a fetch of the room's pins, pin / unpin calls, and a
/// socket event so other members update live. The UI only depends on
/// [roomPinsProvider] and [PinnedMessages.pin] / [PinnedMessages.unpin].
final pinnedMessagesProvider = NotifierProvider<PinnedMessages, Map<String, List<PinnedMessage>>>(
  PinnedMessages.new,
);

/// One room's pins, newest first.
final roomPinsProvider = Provider.autoDispose.family<List<PinnedMessage>, String>(
  (ref, roomId) => ref.watch(pinnedMessagesProvider.select((byRoom) => byRoom[roomId] ?? const [])),
);

class PinnedMessages extends Notifier<Map<String, List<PinnedMessage>>> {
  @override
  Map<String, List<PinnedMessage>> build() => const {};

  /// False if the room is full or the message is already pinned or local.
  bool pin(String roomId, RoomMessage message) {
    final current = state[roomId] ?? const [];
    if (message.isLocal || current.length >= maxPinnedMessages) return false;
    if (current.any((p) => p.message.id == message.id)) return false;
    // Newest first: the banner opens on the latest announcement.
    final pin = PinnedMessage(message: message, pinnedAt: DateTime.now());
    state = {
      ...state,
      roomId: [pin, ...current],
    };
    return true;
  }

  void unpin(String roomId, String messageId) {
    final current = state[roomId] ?? const [];
    final next = current.where((p) => p.message.id != messageId).toList();
    if (next.length == current.length) return;
    state = {...state, roomId: next};
  }
}
