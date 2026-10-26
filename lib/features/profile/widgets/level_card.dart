import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/level_system.dart';
import '../providers/user_level_provider.dart';

/// Level, XP meter and where the XP came from. Port of the level card in RN
/// `ProfileIdentityHeader.tsx`.
///
/// Added over RN: while the numbers are the built-in placeholder, a line under
/// the breakdown says so, so nobody takes them for their real activity.
class LevelCard extends StatelessWidget {
  const LevelCard({super.key, required this.level});

  final UserLevel level;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final p = level.progress;
    final activity = level.activity;
    final tabular = const [FontFeature.tabularFigures()];

    final xpLabel = p.isMaxLevel
        ? '${formatXp(p.totalXp)} XP'
        : '${formatXp(p.xpIntoLevel)} / ${formatXp(p.xpForLevel)} XP';
    final nextUp = p.isMaxLevel
        ? 'Top level reached'
        : '${formatXp(p.xpToNextLevel)} XP to Level ${p.level + 1}';

    return ChummeGlassSurface(
      padding: const EdgeInsets.all(ChummeSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 10,
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: chumme.fills.brandBtn,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: Text(
                    'LVL ${p.level}',
                    semanticsLabel: 'Level ${p.level}',
                    style: t.labelMedium?.copyWith(
                      color: c.textOnBrand,
                      fontWeight: ChummeType.bold,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  p.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleSmall?.copyWith(color: c.textPrimary),
                ),
              ),
              Text(
                xpLabel,
                style: t.bodySmall?.copyWith(color: c.textSecondary, fontFeatures: tabular),
              ),
            ],
          ),
          const SizedBox(height: ChummeSpace.s3),
          _XpMeter(
            progress: p.progress,
            label: 'Level ${p.level}, ${p.title}',
            value: p.isMaxLevel ? '$xpLabel. Top level reached.' : '$xpLabel. $nextUp.',
          ),
          const SizedBox(height: ChummeSpace.s2),
          Text(
            nextUp,
            style: t.bodySmall?.copyWith(fontSize: ChummeType.bodySm, color: c.textMuted),
          ),
          const SizedBox(height: ChummeSpace.s3),
          Divider(height: 1, color: c.hairlineFaint),
          const SizedBox(height: ChummeSpace.s3),
          IntrinsicHeight(
            child: Row(
              children: [
                _XpStat(
                  icon: PhosphorIconsRegular.microphone,
                  count: activity.takes,
                  noun: 'take',
                  source: XpSource.take,
                ),
                VerticalDivider(width: 1, color: c.hairlineFaint),
                _XpStat(
                  icon: PhosphorIconsRegular.megaphone,
                  count: activity.chants,
                  noun: 'chant',
                  source: XpSource.chant,
                ),
                VerticalDivider(width: 1, color: c.hairlineFaint),
                _XpStat(
                  icon: PhosphorIconsRegular.calendarBlank,
                  count: activity.events,
                  noun: 'event',
                  source: XpSource.event,
                ),
              ],
            ),
          ),
          if (level.isPlaceholder) ...[
            const SizedBox(height: ChummeSpace.s3),
            Text(
              'Sample numbers for now. Your real activity will show here soon.',
              textAlign: TextAlign.center,
              style: t.bodySmall?.copyWith(fontSize: ChummeType.caption, color: c.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

/// The XP bar. Fills from empty when it first appears, and eases to a new
/// value; reduced motion jumps straight there.
class _XpMeter extends StatelessWidget {
  const _XpMeter({required this.progress, required this.label, required this.value});

  final double progress;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final target = progress.isFinite ? progress.clamp(0.0, 1.0) : 0.0;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      container: true,
      label: label,
      value: value,
      excludeSemantics: true,
      child: Container(
        height: 10,
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: chumme.colors.glassSurfaceStrong,
        ),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: target),
          duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 850),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) => FractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: t,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: const StadiumBorder(),
                color: chumme.colors.brandPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One column of the breakdown, read out as one sentence.
class _XpStat extends StatelessWidget {
  const _XpStat({
    required this.icon,
    required this.count,
    required this.noun,
    required this.source,
  });

  final IconData icon;
  final int count;
  final String noun;
  final XpSource source;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final plural = '${noun}s';

    return Expanded(
      child: Semantics(
        container: true,
        label:
            '${formatXp(count)} ${count == 1 ? noun : plural}, '
            '${formatXp(count * source.xp)} XP',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s1),
          child: Column(
            spacing: 3,
            children: [
              Icon(icon, size: 16, color: c.pink300),
              Text(
                formatXp(count),
                style: t.titleMedium?.copyWith(
                  color: c.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                plural.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.labelSmall?.copyWith(color: c.textMuted, letterSpacing: 0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
