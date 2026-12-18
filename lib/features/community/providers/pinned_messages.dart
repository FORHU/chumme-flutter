/// Most pins a room holds at once, as chumme-api `RoomMessagePinSvc.MAX_PINS`.
/// Past this the banner stops being a short list of announcements and becomes
/// a second, worse message list.
///
/// Pins themselves live on the server: `ChatRoomState.pins` holds the room's,
/// which every member sees, and only a Community Admin can change
/// (`ChatRoomController.setPinned`).
const maxPinnedMessages = 5;
