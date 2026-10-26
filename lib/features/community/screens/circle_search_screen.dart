import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/debouncer.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/circle_search.dart';
import '../data/room_category.dart';
import '../widgets/circle_row.dart';

/// What the person did in the search.
sealed class CircleSearchOutcome {}

final class PickedCircle extends CircleSearchOutcome {
  PickedCircle(this.circle);
  final RoomCategory circle;
}

final class StartCircle extends CircleSearchOutcome {}

/// Full-screen Circle search from the Circles header (RN `CircleSearchModal`):
/// the busiest Circles before you type, ranked matches after, and a way to
/// start one when nothing fits. Null when closed.
Future<CircleSearchOutcome?> showCircleSearch(
  BuildContext context, {
  required List<RoomCategory> circles,
}) => Navigator.of(context).push<CircleSearchOutcome>(
  MaterialPageRoute(fullscreenDialog: true, builder: (_) => _CircleSearchScreen(circles: circles)),
);

class _CircleSearchScreen extends StatefulWidget {
  const _CircleSearchScreen({required this.circles});

  final List<RoomCategory> circles;

  @override
  State<_CircleSearchScreen> createState() => _CircleSearchScreenState();
}

class _CircleSearchScreenState extends State<_CircleSearchScreen> {
  final _query = TextEditingController();
  final _debounce = Debouncer();

  @override
  void initState() {
    super.initState();
    _query.addListener(() {
      // Typing waits for the last key; clearing shows the full list at once.
      if (_query.text.isEmpty) {
        _debounce.cancel();
        setState(() {});
      } else {
        _debounce(() => setState(() {}));
      }
    });
  }

  @override
  void dispose() {
    _debounce.cancel();
    _query.dispose();
    super.dispose();
  }

  /// Clear first; a second press closes, as RN.
  void _clearOrClose() => _query.text.isEmpty ? Navigator.of(context).pop() : _query.clear();

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final q = _query.text.trim();
    final results = searchCircles(widget.circles, q);
    final busiest = q.isEmpty ? busiestCircles(widget.circles) : const <RoomCategory>[];

    Widget row(RoomCategory circle) => Padding(
      padding: const EdgeInsets.only(bottom: ChummeSpace.s3),
      child: CircleRow(
        name: circle.name,
        membersCount: circle.membersCount,
        color: circleColor(circle, widget.circles.indexOf(circle)),
        imageUrl: circle.imageUrl,
        emojiIcon: circle.emojiIcon,
        fallbackEmoji: '🌍',
        tag: circle.tags.firstOrNull,
        onPressed: () => Navigator.of(context).pop(PickedCircle(circle)),
      ),
    );

    final start = ChummeButton(
      label: 'Start a circle',
      variant: ChummeButtonVariant.secondary,
      onPressed: () => Navigator.of(context).pop(StartCircle()),
    );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: ChummeSpace.s4,
        title: TextField(
          controller: _query,
          autofocus: true,
          autocorrect: false,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search circles…',
            prefixIcon: const Icon(PhosphorIconsRegular.magnifyingGlass, size: 19),
            isDense: true,
            filled: true,
            fillColor: c.surfaceCard,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(ChummeRadius.pill),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: q.isEmpty ? 'Close search' : 'Clear search',
            onPressed: _clearOrClose,
            icon: const Icon(PhosphorIconsRegular.x),
          ),
          const SizedBox(width: ChummeSpace.s2),
        ],
      ),
      body: q.isNotEmpty && results.isEmpty
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ChummeStateView(
                  icon: PhosphorIconsRegular.magnifyingGlass,
                  title: 'No circles match “$q”',
                  subtitle: 'Try another name, or start this one yourself.',
                ),
                start,
              ],
            )
          : ListView(
              padding: const EdgeInsets.all(ChummeSpace.s4),
              children: [
                if (q.isEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: ChummeSpace.s3),
                    child: Text(
                      'Busiest circles',
                      style: t.titleSmall?.copyWith(color: c.textSecondary),
                    ),
                  ),
                  for (final circle in busiest) row(circle),
                  const SizedBox(height: ChummeSpace.s2),
                  start,
                ] else
                  for (final circle in results) row(circle),
              ],
            ),
    );
  }
}
