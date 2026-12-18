import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../core/auth/auth_session.dart';
import '../../../../app/router.dart';
import '../../../../ds/chumme_theme.dart';
import '../../../../ds/sheets.dart';
import '../../../../ds/tokens.dart';
import '../../data/circle_drafts.dart';
import '../../data/room_category.dart';
import '../../providers/circle_actions.dart';
import 'circle_code_sheets.dart';
import 'circle_guests_sheet.dart';

IconData visibilityIcon(CircleVisibility visibility) => switch (visibility) {
  CircleVisibility.public => PhosphorIconsRegular.globe,
  CircleVisibility.private => PhosphorIconsRegular.lockSimple,
  CircleVisibility.personal => PhosphorIconsRegular.userCircle,
};

/// A small lock or person beside a Circle's name; nothing for a public one.
class CircleVisibilityIcon extends StatelessWidget {
  const CircleVisibilityIcon(this.visibility, {super.key, this.size = 14, this.color});

  final CircleVisibility visibility;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (visibility == CircleVisibility.public) return const SizedBox.shrink();
    return Semantics(
      label: visibility.label,
      child: Icon(
        visibilityIcon(visibility),
        size: size,
        color: color ?? context.chumme.colors.textMuted,
      ),
    );
  }
}

/// Long-press on a Circle. Its owner gets what fits its kind (the code of a
/// private one, the guest list of a personal one) and Delete; anyone else
/// goes straight to Delete, which the server refuses for them.
Future<void> showCircleOptions(BuildContext context, WidgetRef ref, RoomCategory circle) async {
  final userId = ref.read(currentUserProvider)?.id;
  if (!circle.isOwnedBy(userId)) {
    return confirmDeleteCircle(context, ref, circle);
  }
  final picked = await showChummeSheet<_Option>(
    context,
    builder: (_) => _OptionsSheet(circle: circle),
  );
  if (picked == null || !context.mounted) return;
  switch (picked) {
    case _Option.community:
      await context.push(Routes.communityHubLocation(circle.id));
    case _Option.code:
      await showCircleCode(context, circle);
    case _Option.guests:
      await showCircleGuests(context, circle);
    case _Option.delete:
      await confirmDeleteCircle(context, ref, circle);
  }
}

enum _Option { community, code, guests, delete }

class _OptionsSheet extends StatelessWidget {
  const _OptionsSheet({required this.circle});

  final RoomCategory circle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final error = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(bottom: ChummeSpace.s3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s2),
            child: Row(
              spacing: ChummeSpace.s2,
              children: [
                Flexible(
                  child: Text(
                    circle.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.titleMedium,
                  ),
                ),
                CircleVisibilityIcon(circle.visibility, size: 16),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.forum_outlined),
            title: const Text('Community conversations and tools'),
            onTap: () => Navigator.pop(context, _Option.community),
          ),
          if (circle.visibility == CircleVisibility.private)
            ListTile(
              leading: const Icon(PhosphorIconsRegular.key),
              title: const Text('Share code'),
              onTap: () => Navigator.pop(context, _Option.code),
            ),
          if (circle.visibility == CircleVisibility.personal)
            ListTile(
              leading: const Icon(PhosphorIconsRegular.users),
              title: const Text('Manage access'),
              onTap: () => Navigator.pop(context, _Option.guests),
            ),
          ListTile(
            leading: Icon(PhosphorIconsRegular.trash, color: error),
            title: Text('Delete', style: TextStyle(color: error)),
            onTap: () => Navigator.pop(context, _Option.delete),
          ),
        ],
      ),
    );
  }
}
