/// The one place times and dates are worded. Every screen that shows one
/// goes through here, so a chat, a recording and a fixture read alike.
library;

const monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// 24-hour `HH:mm`, as RN's chat and kickoff times.
String formatClock(DateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

/// `Mar 4`, with the year when it isn't [now]'s: `Dec 24, 2025`.
String formatShortDate(DateTime date, DateTime now) {
  final local = date.toLocal();
  final base = '${monthNames[local.month - 1]} ${local.day}';
  return local.year == now.toLocal().year ? base : '$base, ${local.year}';
}

/// How long ago: Today, Yesterday, `3 days ago`, `2 weeks ago`, then
/// [formatShortDate]. RN `formatDate` in `MusicRecordCard`, which counts whole
/// 24-hour spans rather than calendar days.
String formatRelativeDate(DateTime date, DateTime now) {
  final days = now.difference(date).inHours ~/ 24;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 7) return '$days days ago';
  if (days < 30) {
    final weeks = days ~/ 7;
    return '$weeks week${weeks > 1 ? 's' : ''} ago';
  }
  return formatShortDate(date, now);
}
