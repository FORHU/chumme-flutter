import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../data/sport_models.dart';

/// A team's crest, or its abbreviation in a disc when ESPN has no logo.
class TeamCrest extends StatelessWidget {
  const TeamCrest({super.key, required this.team, this.size = 28});

  final SportTeam team;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.textPrimary.withValues(alpha: 0.08),
        shape: BoxShape.circle,
      ),
      child: Text(
        team.abbreviation.length > 3 ? team.abbreviation.substring(0, 3) : team.abbreviation,
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontSize: size * 0.36, fontWeight: FontWeight.w700, color: c.textMuted),
      ),
    );
    final url = team.logoUrl;
    return ExcludeSemantics(
      child: url == null
          ? fallback
          : Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.contain,
              cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}
