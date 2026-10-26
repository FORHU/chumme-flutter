import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/sheets.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../providers/player_controller.dart';
import 'artwork.dart';
import 'playlist_sheets.dart';

/// "Up Next": the track playing and the queue behind it, which you can reorder,
/// trim, or save as a playlist. RN `QueueDrawer`.
Future<void> showQueueSheet(BuildContext context) =>
    showChummeSheet<void>(context, builder: (_) => const _QueueSheet());

class _QueueSheet extends ConsumerWidget {
  const _QueueSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final player = ref.read(playerProvider.notifier);
    final current = ref.watch(playerProvider.select((s) => s.currentTrack));
    final queue = ref.watch(playerProvider.select((s) => s.queue));

    return SizedBox(
      height: (MediaQuery.sizeOf(context).height * 0.78).clamp(0, 640),
      // A messenger of its own, so the Undo toast shows in the sheet rather
      // than on the page underneath, where the sheet would cover it.
      child: ScaffoldMessenger(
        child: Scaffold(
          backgroundColor: ChummePalette.transparent,
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ChummeSpace.s5,
                  0,
                  ChummeSpace.s3,
                  ChummeSpace.s2,
                ),
                child: Row(
                  children: [
                    Expanded(child: Text('Up Next', style: t.titleLarge)),
                    TextButton(
                      onPressed: queue.isEmpty
                          ? null
                          : () => showCreatePlaylistSheet(
                              context,
                              initialTracks: [?current, ...queue],
                            ),
                      child: const Text('Save as playlist'),
                    ),
                    TextButton(
                      onPressed: queue.isEmpty ? null : player.clearQueue,
                      child: Text(
                        'Clear',
                        style: TextStyle(color: queue.isEmpty ? null : ChummePalette.coral400),
                      ),
                    ),
                  ],
                ),
              ),
              if (current != null)
                ListTile(
                  tileColor: c.brandPrimary.withValues(alpha: 0.1),
                  leading: Artwork(
                    imageUrl: current.coverUrl,
                    size: 44,
                    radius: 8,
                    fallbackKey: current.title,
                  ),
                  title: Text(current.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(current.artistLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Text('Playing', style: t.labelSmall?.copyWith(color: c.brandPrimary)),
                ),
              Expanded(
                child: queue.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: ChummeSpace.s1,
                          children: [
                            Text(
                              'Nothing up next',
                              style: t.titleSmall?.copyWith(color: c.textSecondary),
                            ),
                            Text(
                              'Add songs to keep the music going',
                              style: t.bodySmall?.copyWith(color: c.textMuted),
                            ),
                          ],
                        ),
                      )
                    : ReorderableListView.builder(
                        buildDefaultDragHandles: false,
                        itemCount: queue.length,
                        onReorderItem: player.reorderQueue,
                        itemBuilder: (context, i) {
                          final track = queue[i];
                          return ListTile(
                            // Index in the key: the same song can be queued twice.
                            key: ValueKey('${track.id}-$i'),
                            leading: Artwork(
                              imageUrl: track.coverUrl,
                              size: 44,
                              radius: 8,
                              fallbackKey: track.title,
                            ),
                            title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                              track.artistLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Remove ${track.title} from queue',
                                  icon: Icon(PhosphorIconsRegular.x, size: 18, color: c.textMuted),
                                  onPressed: () {
                                    player.removeFromQueue(i);
                                    ScaffoldMessenger.of(context).undoToast(
                                      'Removed "${track.title}" from the queue',
                                      () => player.insertIntoQueue(i, track),
                                    );
                                  },
                                ),
                                ReorderableDragStartListener(
                                  index: i,
                                  child: Semantics(
                                    label: 'Reorder ${track.title}',
                                    child: Padding(
                                      padding: const EdgeInsets.all(ChummeSpace.s2),
                                      child: Icon(
                                        PhosphorIconsBold.dotsSixVertical,
                                        size: 20,
                                        color: c.textMuted,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
