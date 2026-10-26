import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';

/// The small spaced capitals over each block of the Crowdsinging room screens
/// ("SONGS", "WHO CAN JOIN", "LIVE NOW · 5"). 12px, so they stay readable.
class RoomSectionLabel extends StatelessWidget {
  const RoomSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: context.chumme.colors.textSecondary,
        fontSize: ChummeType.bodySm,
        fontWeight: FontWeight.w600,
        letterSpacing: 1,
      ),
    ),
  );
}
