import 'package:chumme/features/profile/data/level_system.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('levels start on the triangular curve', () {
    expect([for (var l = 1; l <= 6; l++) totalXpForLevel(l)], [0, 100, 300, 600, 1000, 1500]);
    expect(levelFromXp(0), 1);
    expect(levelFromXp(99), 1);
    expect(levelFromXp(100), 2);
    expect(levelFromXp(1499), 5);
    expect(levelFromXp(1500), 6);
    expect(levelFromXp(-50), 1);
  });

  test('RN’s placeholder tally is level 5, 60% to 6', () {
    const activity = ActivityCounts(takes: 14, chants: 40, events: 7);
    final p = LevelProgress.fromXp(activity.xp);
    expect(activity.xp, 1300);
    expect(p.level, 5);
    expect(p.title, 'Regular', reason: 'levels 5–8');
    expect(p.xpIntoLevel, 300);
    expect(p.xpForLevel, 500);
    expect(p.xpToNextLevel, 200);
    expect(p.progress, closeTo(0.6, 1e-9));
  });

  test('pins at the top level', () {
    final p = LevelProgress.fromXp(totalXpForLevel(maxLevel) + 5000);
    expect(p.level, maxLevel);
    expect(p.isMaxLevel, isTrue);
    expect(p.progress, 1);
    expect(p.xpToNextLevel, 0);
    expect(p.title, 'Legend');
  });

  test('formats thousands', () {
    expect(formatXp(0), '0');
    expect(formatXp(1300), '1,300');
    expect(formatXp(1234567), '1,234,567');
  });
}
