import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';

/// Bubble-shaped placeholders while a room's history loads, sitting at the
/// bottom like the real list (RN `ChatMessageListSkeleton`).
class ChatMessageListSkeleton extends StatelessWidget {
  const ChatMessageListSkeleton({super.key, this.count = 7});

  /// How many bubbles, up to 7; fewer for a short box like a thread sheet.
  final int count;

  /// Same mix as RN: who sent it, how wide, how many lines.
  static const _rows = [
    (own: false, width: 0.62, lines: 2),
    (own: true, width: 0.44, lines: 1),
    (own: false, width: 0.50, lines: 1),
    (own: true, width: 0.66, lines: 2),
    (own: false, width: 0.38, lines: 1),
    (own: false, width: 0.70, lines: 2),
    (own: true, width: 0.48, lines: 1),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final width = MediaQuery.sizeOf(context).width;
    const radius = Radius.circular(18);
    const tail = Radius.circular(4);

    return ChummeSkeleton(
      label: 'Loading messages',
      // Anchored to the bottom like the real list; on a short screen the
      // oldest rows are cut off at the top instead of overflowing.
      child: SingleChildScrollView(
        reverse: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(ChummeSpace.s2, 0, ChummeSpace.s2, ChummeSpace.s3),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            for (final row in _rows.take(count))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3, vertical: 3),
                child: Row(
                  mainAxisAlignment: row.own ? MainAxisAlignment.end : MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: ChummeSpace.s2,
                  children: [
                    if (!row.own) const ChummeSkeletonBar(width: 28, height: 28, radius: 14),
                    SizedBox(
                      width: width * row.width * 0.75,
                      child: Column(
                        crossAxisAlignment: row.own
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        spacing: 5,
                        children: [
                          if (!row.own) const ChummeSkeletonBar(width: 62, height: 9, radius: 4),
                          Container(
                            height: row.lines == 2 ? 52 : 34,
                            decoration: BoxDecoration(
                              color: row.own
                                  ? ChummePalette.pinkLegacy.withValues(alpha: 0.28)
                                  : c.surfaceCard,
                              borderRadius: BorderRadius.only(
                                topLeft: radius,
                                topRight: radius,
                                bottomLeft: row.own ? radius : tail,
                                bottomRight: row.own ? tail : radius,
                              ),
                            ),
                          ),
                          const ChummeSkeletonBar(width: 30, height: 8, radius: 4),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
