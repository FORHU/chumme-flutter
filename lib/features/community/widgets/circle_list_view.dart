import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/api/api_exception.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import 'circle_list_skeleton.dart';

/// A searchable, pull-to-refresh list of Circles or rooms, with every state
/// the RN screens have: skeleton on first load, error with retry when nothing
/// is cached, a banner when a refresh fails over cached rows, empty, and "no
/// match" for a search.
class CircleListView<T> extends StatelessWidget {
  const CircleListView({
    super.key,
    required this.items,
    required this.query,
    required this.matches,
    required this.itemBuilder,
    required this.onRefresh,
    required this.errorTitle,
    required this.emptyIcon,
    required this.emptyTitle,
    this.emptySubtitle,
    this.header,
  });

  final AsyncValue<List<T>> items;
  final String query;
  final bool Function(T item, String query) matches;

  /// [index] is the item's position in the full list, not the filtered one,
  /// so anything keyed on it (a fallback colour) holds still while searching.
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final Future<void> Function() onRefresh;
  final String errorTitle;
  final IconData emptyIcon;
  final String emptyTitle;
  final String? emptySubtitle;

  /// Scrolls with the list, above the rows.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final error = items.error;
    final message = error is ApiException ? error.message : (error == null ? null : '$error');

    final list = items.value;
    if (list == null) {
      if (error != null && !items.isLoading) {
        return ChummeStateView(
          icon: PhosphorIconsRegular.warningCircle,
          title: errorTitle,
          subtitle: message,
          onRetry: onRefresh,
        );
      }
      return const CircleListSkeleton();
    }

    final visible = [
      for (final (i, item) in list.indexed)
        if (matches(item, query)) (i, item),
    ];
    final q = query.trim();

    final Widget? state = visible.isNotEmpty
        ? null
        : q.isNotEmpty
        ? ChummeStateView(
            icon: PhosphorIconsRegular.magnifyingGlass,
            title: 'No circles match “$q”',
            subtitle: 'Try a different search.',
          )
        : ChummeStateView(icon: emptyIcon, title: emptyTitle, subtitle: emptySubtitle);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: CustomScrollView(
        // Pull-to-refresh works on a short list or an empty state too.
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          // A failed refresh keeps the cached rows; this says they may be stale.
          if (error != null && !items.isLoading)
            SliverToBoxAdapter(
              child: _RefreshFailedBanner(message: message, onRetry: onRefresh),
            ),
          if (header != null) SliverToBoxAdapter(child: header),
          if (state != null)
            SliverFillRemaining(hasScrollBody: false, child: state)
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                ChummeSpace.s4,
                ChummeSpace.s4,
                ChummeSpace.s4,
                ChummeSpace.s6,
              ),
              sliver: SliverList.separated(
                itemCount: visible.length,
                separatorBuilder: (_, _) => const SizedBox(height: ChummeSpace.s3),
                itemBuilder: (context, i) => itemBuilder(context, visible[i].$2, visible[i].$1),
              ),
            ),
        ],
      ),
    );
  }
}

class _RefreshFailedBanner extends StatelessWidget {
  const _RefreshFailedBanner({required this.message, required this.onRetry});

  final String? message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Container(
      margin: const EdgeInsets.fromLTRB(ChummeSpace.s4, ChummeSpace.s3, ChummeSpace.s4, 0),
      padding: const EdgeInsets.only(left: ChummeSpace.s4),
      decoration: BoxDecoration(
        color: c.surfaceCard,
        borderRadius: BorderRadius.circular(ChummeRadius.sm),
        border: Border.all(color: c.borderStrong),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message ?? 'Unable to refresh circles',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.textSecondary),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
