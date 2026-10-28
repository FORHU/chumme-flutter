import 'package:chumme/ds/dates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 10, 16, 12);

  test('formatRelativeDate counts days, then weeks, then shows the date', () {
    String ago(Duration d) => formatRelativeDate(now.subtract(d), now);

    expect(ago(const Duration(hours: 3)), 'Today');
    expect(ago(const Duration(hours: 30)), 'Yesterday');
    expect(ago(const Duration(days: 3)), '3 days ago');
    expect(ago(const Duration(days: 8)), '1 week ago');
    expect(ago(const Duration(days: 20)), '2 weeks ago');
    expect(formatRelativeDate(DateTime(2026, 3, 4), now), 'Mar 4');
    expect(formatRelativeDate(DateTime(2025, 12, 24), now), 'Dec 24, 2025');
  });

  test('formatClock is 24-hour HH:mm', () {
    expect(formatClock(DateTime(2026, 1, 1, 9, 5)), '09:05');
    expect(formatClock(DateTime(2026, 1, 1, 21, 40)), '21:40');
  });
}
