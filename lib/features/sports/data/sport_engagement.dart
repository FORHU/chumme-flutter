import '../../../core/api/json.dart';
import 'sport_models.dart';

class SportEngagement {
  const SportEngagement({
    required this.predictionsOpen,
    required this.drawAllowed,
    required this.remindersAvailable,
    required this.votes,
    this.myPrediction,
    this.reminderMinutes,
    this.reminderStatus,
  });

  factory SportEngagement.fromJson(Json json) {
    final votes = json['votes'] is Map ? json['votes'] as Map : const {};
    final reminder = json['reminder'] is Map ? json['reminder'] as Map : const {};
    return SportEngagement(
      predictionsOpen: json['predictionsOpen'] == true,
      drawAllowed: json['drawAllowed'] == true,
      remindersAvailable: json['remindersAvailable'] == true,
      myPrediction: json['myPrediction'] as String?,
      votes: {
        for (final choice in ['HOME', 'AWAY', 'DRAW'])
          choice: (votes[choice] as num?)?.toInt() ?? 0,
      },
      reminderMinutes: (reminder['minutesBefore'] as num?)?.toInt(),
      reminderStatus: reminder['status'] as String?,
    );
  }

  final bool predictionsOpen;
  final bool drawAllowed;
  final bool remindersAvailable;
  final Map<String, int> votes;
  final String? myPrediction;
  final int? reminderMinutes;
  final String? reminderStatus;

  int get totalVotes => votes.values.fold(0, (sum, count) => sum + count);
}

String matchVoicePrompt(SportFixture fixture) {
  if (fixture.status == SportEventStatus.halftime) {
    return 'What would you change for the second half?';
  }
  if (fixture.isFinished) return 'Who changed the game? Share your take.';
  if (fixture.isLive) return 'What’s the biggest moment so far?';
  if (fixture.status == SportEventStatus.postponed ||
      fixture.status == SportEventStatus.cancelled) {
    return 'How does the schedule change affect your team?';
  }
  return 'Who wins, and why? Tell the fans your prediction.';
}
