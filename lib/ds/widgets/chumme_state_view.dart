import 'package:flutter/material.dart';

import '../chumme_theme.dart';
import '../tokens.dart';

/// Centred empty / error state: icon, title, optional subtitle, and Retry
/// (or another [actionLabel]) when there's something to do about it. An
/// empty list should name its next step this way ("Create playlist").
class ChummeStateView extends StatelessWidget {
  const ChummeStateView({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onRetry,
    this.actionLabel = 'Retry',
    this.action,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onRetry;

  /// The button's label, e.g. "Search all leagues". Shown with [onRetry].
  final String actionLabel;

  /// In place of the [onRetry] button, for a next step that isn't one
  /// plain button (two choices, or one that depends on who's looking).
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    // In a list (unbounded height) the scroll view is just its child's size.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(ChummeSpace.s6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: ChummeSpace.s1,
          children: [
            Icon(icon, size: 40, color: c.textMuted),
            const SizedBox(height: ChummeSpace.s2),
            Text(
              title,
              textAlign: TextAlign.center,
              style: t.titleSmall?.copyWith(color: c.textSecondary),
            ),
            if (subtitle != null)
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: t.bodySmall?.copyWith(color: c.textMuted),
              ),
            if (action != null) ...[
              const SizedBox(height: ChummeSpace.s3),
              action!,
            ] else if (onRetry != null) ...[
              const SizedBox(height: ChummeSpace.s3),
              FilledButton(onPressed: onRetry, child: Text(actionLabel)),
            ],
          ],
        ),
      ),
    );
  }
}
