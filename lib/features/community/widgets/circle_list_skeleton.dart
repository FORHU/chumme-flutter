import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';

/// Placeholder rows while a Circles list loads (RN `SubcategoryGridSkeleton`).
class CircleListSkeleton extends StatelessWidget {
  const CircleListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return ChummeSkeleton(
      label: 'Loading circles',
      child: ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(ChummeSpace.s4),
        itemCount: 6,
        separatorBuilder: (_, _) => const SizedBox(height: ChummeSpace.s3),
        itemBuilder: (_, _) => Container(
          padding: const EdgeInsets.all(ChummeSpace.s4),
          decoration: BoxDecoration(
            color: c.surfaceCard,
            borderRadius: BorderRadius.circular(ChummeRadius.md),
            border: Border.all(color: c.borderSubtle),
          ),
          child: const Row(
            spacing: ChummeSpace.s4,
            children: [
              ChummeSkeletonBar(width: 44, height: 44),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: ChummeSpace.s2,
                children: [
                  ChummeSkeletonBar(width: 140, height: 14),
                  ChummeSkeletonBar(width: 90, height: 12),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
