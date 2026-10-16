import 'package:flutter/material.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import 'artwork.dart';

/// One row of an [showOptionsSheet].
class SheetAction {
  const SheetAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  /// Drawn in the error colour: delete, remove.
  final bool destructive;
}

/// A bottom sheet of actions for a song or a collection, headed by its
/// artwork and name. RN `OptionsSheet`. Each action closes the sheet first,
/// then runs, so one that opens another sheet or dialog doesn't stack on this
/// one.
Future<void> showOptionsSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  String? artworkUrl,
  required List<SheetAction> actions,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final c = sheetContext.chumme.colors;
      final t = Theme.of(sheetContext).textTheme;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.8),
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: ChummeSpace.s2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ChummeSpace.s5,
                    0,
                    ChummeSpace.s5,
                    ChummeSpace.s3,
                  ),
                  child: Row(
                    spacing: ChummeSpace.s3,
                    children: [
                      Artwork(imageUrl: artworkUrl, size: 48, radius: 8, fallbackKey: title),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.titleSmall,
                            ),
                            if (subtitle != null && subtitle.isNotEmpty)
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.bodySmall?.copyWith(color: c.textMuted),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: c.borderSubtle),
                for (final action in actions)
                  ListTile(
                    leading: Icon(
                      action.icon,
                      color: action.destructive ? ChummePalette.coral400 : c.textSecondary,
                    ),
                    title: Text(
                      action.label,
                      style: t.bodyLarge?.copyWith(
                        color: action.destructive ? ChummePalette.coral400 : c.textPrimary,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      action.onPressed();
                    },
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
