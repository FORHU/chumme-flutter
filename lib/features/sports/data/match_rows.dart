import 'sport_message.dart';

/// One line of the match room: a [MatchPairRow] holds up to one message from
/// each side, a [MatchSystemRow] belongs to neither and spans the width.
sealed class MatchRow {
  const MatchRow(this.key);

  /// Stable while the line's messages are, so the list keeps its rows.
  final String key;
}

class MatchSystemRow extends MatchRow {
  MatchSystemRow(this.message) : super(message.id);

  final SportMessage message;
}

class MatchPairRow extends MatchRow {
  MatchPairRow(this.left, this.right) : super('${left?.id ?? '-'}|${right?.id ?? '-'}');

  /// The rival's message.
  final SportMessage? left;

  /// Yours: your side is always the right column.
  final SportMessage? right;
}

/// Packs the two columns independently. Port of RN `buildMatchRows`.
///
/// One message per full-width row leaves a hole beside every message, so a
/// run of five from one side punches five holes down the other. Pairing the
/// nth message of one side with the nth of the other keeps each column
/// continuous; across columns the order is only roughly by time, which is
/// fine for two sets of fans shouting past each other.
///
/// A system message ("Kick off", "GOAL — 1-0") restarts the pairing: what was
/// said before a goal belongs above it.
///
/// [messages] are newest first, and so is the result (the list is reversed).
/// Pairs are built from the oldest up, so a new message only ever changes the
/// last row instead of re-pairing (and re-keying) the whole column.
List<MatchRow> buildMatchRows(List<SportMessage> messages, String? mySideId) {
  final rows = <MatchRow>[];
  var left = <SportMessage>[];
  var right = <SportMessage>[];

  void flush() {
    final height = left.length > right.length ? left.length : right.length;
    for (var i = 0; i < height; i++) {
      rows.add(MatchPairRow(i < left.length ? left[i] : null, i < right.length ? right[i] : null));
    }
    left = [];
    right = [];
  }

  for (final message in messages.reversed) {
    if (message.isSystem) {
      flush();
      rows.add(MatchSystemRow(message));
    } else if (mySideId != null && message.sportTeamId == mySideId) {
      right.add(message);
    } else {
      left.add(message);
    }
  }
  flush();
  return rows.reversed.toList();
}
