/// Voice and video limits inside a Circle chat. Sports match rooms keep the
/// shorter default in `voice_recording.dart`.
const communityMemberVoiceMaxDuration = Duration(seconds: 7);
const communityAdminVoiceMaxDuration = Duration(seconds: 30);
const communityAdminVideoMaxDuration = Duration(seconds: 30);

/// Different emojis one person can leave on one message. Matches
/// `MAX_REACTIONS_PER_USER` in chumme-api `room-message-reaction.service.ts`.
const maxReactionsPerUser = 3;

/// The quick picks in a message's long-press menu.
const quickReactions = ['❤️', '😂', '🔥', '👏', '😮', '😢'];
