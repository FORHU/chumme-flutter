import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';

/// Scoreboard-strip placeholders while the list loads (RN `FixtureCardSkeleton`).
class FixtureListSkeleton extends StatelessWidget {
  const FixtureListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    const side = SizedBox(
      width: 74,
      child: Column(
        spacing: 6,
        children: [
          ChummeSkeletonBar(width: 46, height: 46, radius: 23),
          ChummeSkeletonBar(width: 48, height: 10),
        ],
      ),
    );
    const score = SizedBox(
      width: 46,
      child: Center(child: ChummeSkeletonBar(width: 24, height: 24)),
    );
    return ChummeSkeleton(
      label: 'Loading fixtures',
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, ChummeSpace.s3, 12, 0),
        children: [
          for (var i = 0; i < 5; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
              decoration: BoxDecoration(
                color: c.bgCanvas,
                borderRadius: BorderRadius.circular(ChummeRadius.md),
                border: Border.all(color: c.textPrimary.withValues(alpha: 0.05)),
              ),
              child: const Row(
                children: [
                  side,
                  score,
                  Expanded(
                    child: Column(
                      spacing: 6,
                      children: [
                        ChummeSkeletonBar(width: 36, height: 8),
                        ChummeSkeletonBar(width: 56, height: 12),
                        ChummeSkeletonBar(width: 44, height: 12, radius: 6),
                      ],
                    ),
                  ),
                  score,
                  side,
                ],
              ),
            ),
        ],
      ),
    );
  }
}
