/// Chumme's experience/level curve. Port of RN
/// `modules/profile/level/levelSystem.ts`: pure maths, no I/O.
///
/// XP comes from the three things the app asks people to do: record a take,
/// join a chant, show up to an event. Weights are rarity-ordered.
///
/// The cost of level N → N+1 is `levelStep * N`, so level L begins at the
/// triangular number `levelStep * (L-1) * L / 2`:
///
///   L1 = 0 · L2 = 100 · L3 = 300 · L4 = 600 · L5 = 1000 · L6 = 1500 …
///
/// which has a closed-form inverse, so [levelFromXp] never loops.
library;

import 'dart:math' as math;

enum XpSource {
  take(25),
  chant(15),
  event(50);

  const XpSource(this.xp);

  /// XP awarded per action. Never inline these.
  final int xp;
}

/// Raw activity tallies the level is computed from.
class ActivityCounts {
  const ActivityCounts({required this.takes, required this.chants, required this.events});

  /// Recording takes captured in the studio.
  final int takes;

  /// Chants joined in a match or community room.
  final int chants;

  /// Events attended.
  final int events;

  int get xp =>
      _count(takes) * XpSource.take.xp +
      _count(chants) * XpSource.chant.xp +
      _count(events) * XpSource.event.xp;
}

const levelStep = 100;
const maxLevel = 99;

/// Index 0 covers levels 1–4, index 1 levels 5–8, and so on; the last name
/// holds for everything above.
const levelTitles = [
  'Newcomer',
  'Regular',
  'Supporter',
  'Frontrower',
  'Chant Leader',
  'Terrace Icon',
  'Legend',
];

const _levelsPerTitle = 4;

int _count(num value) => value.isFinite && value > 0 ? value.floor() : 0;

/// Lifetime XP at which [level] begins. `totalXpForLevel(1)` is 0.
int totalXpForLevel(int level) {
  final l = level.clamp(1, maxLevel);
  return levelStep * (l - 1) * l ~/ 2;
}

/// Inverse of [totalXpForLevel]: `L = ⌊(1 + √(1 + 8·xp/STEP)) / 2⌋`.
int levelFromXp(int totalXp) {
  final xp = _count(totalXp);
  final level = ((1 + math.sqrt(1 + 8 * xp / levelStep)) / 2).floor();
  return level.clamp(1, maxLevel);
}

String levelTitle(int level) {
  final band = (math.max(level, 1) - 1) ~/ _levelsPerTitle;
  return levelTitles[math.min(band, levelTitles.length - 1)];
}

/// Everything a level UI needs, derived from lifetime XP.
class LevelProgress {
  const LevelProgress._({
    required this.level,
    required this.title,
    required this.totalXp,
    required this.xpIntoLevel,
    required this.xpForLevel,
    required this.xpToNextLevel,
    required this.progress,
    required this.isMaxLevel,
  });

  factory LevelProgress.fromXp(int totalXp) {
    final xp = _count(totalXp);
    final level = levelFromXp(xp);
    final isMax = level >= maxLevel;
    final forLevel = isMax ? 0 : levelStep * level;
    final into = isMax ? 0 : xp - totalXpForLevel(level);
    return LevelProgress._(
      level: level,
      title: levelTitle(level),
      totalXp: xp,
      xpIntoLevel: into,
      xpForLevel: forLevel,
      xpToNextLevel: isMax ? 0 : forLevel - into,
      progress: isMax ? 1 : into / forLevel,
      isMaxLevel: isMax,
    );
  }

  /// 1…[maxLevel].
  final int level;
  final String title;
  final int totalXp;

  /// XP earned since this level started.
  final int xpIntoLevel;

  /// What the whole of this level is worth: the progress bar's denominator.
  final int xpForLevel;

  /// 0 at [maxLevel].
  final int xpToNextLevel;

  /// 0–1. 1 at [maxLevel].
  final double progress;
  final bool isMaxLevel;
}

/// 1300 → "1,300".
String formatXp(int value) =>
    value.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
