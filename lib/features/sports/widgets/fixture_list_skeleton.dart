import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/widgets/widgets.dart';

/// Fixture-shaped placeholders while the list loads (RN `FixtureCardSkeleton`).
class FixtureListSkeleton extends StatelessWidget {
  const FixtureListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    Widget team() => const Row(
      spacing: 11,
      children: [
        ChummeSkeletonBar(width: 28, height: 28, radius: 14),
        Expanded(child: ChummeSkeletonBar(height: 14)),
        ChummeSkeletonBar(width: 20, height: 14),
      ],
    );
    return ChummeSkeleton(
      label: 'Loading fixtures',
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: c.bgCanvas,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.textPrimary.withValues(alpha: 0.05)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  const FractionallySizedBox(
                    widthFactor: 0.28,
                    child: ChummeSkeletonBar(height: 12),
                  ),
                  team(),
                  team(),
                  const ChummeSkeletonBar(height: 44, radius: 11),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
