import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'chumme_state_view.dart';

/// What every search shows when nothing matches: the words searched for, and
/// a button that clears them. [action] replaces that button where there's a
/// better next step as well (start the Circle that wasn't found).
class ChummeNoResults extends StatelessWidget {
  const ChummeNoResults({
    super.key,
    required this.query,
    required this.onClear,
    this.subtitle = 'Check the spelling or try other words.',
    this.action,
  });

  final String query;

  /// Empties the search field. Null leaves the button out.
  final VoidCallback? onClear;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ChummeStateView(
    icon: PhosphorIconsRegular.magnifyingGlass,
    title: 'No results for “${query.trim()}”',
    subtitle: subtitle,
    actionLabel: 'Clear search',
    onRetry: onClear,
    action: action,
  );
}
