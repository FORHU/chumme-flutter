import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/studio_events.dart';

String queueSemanticLabel(int count) => 'Queue, $count ${count == 1 ? 'song' : 'songs'}';

/// The queue glyph, with a pink count badge once anything is queued. RN
/// `QueueIcon`.
class QueueIcon extends StatelessWidget {
  const QueueIcon({super.key, required this.count, this.size = 22});

  final int count;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(
          PhosphorIconsRegular.playlist,
          size: size,
          color: c.textPrimary.withValues(alpha: 0.6),
        ),
        if (count > 0)
          Positioned(
            top: -4,
            right: -8,
            child: Container(
              constraints: const BoxConstraints(minWidth: 16),
              height: 16,
              padding: const EdgeInsets.symmetric(horizontal: 3),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.brandPrimary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$count',
                style: t.labelSmall?.copyWith(
                  fontSize: ChummeType.caption,
                  color: c.textPrimary,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

const contextRowHeight = 52.0;

/// "Up next" chip under the controls (host and singer). RN `ContextRow`.
class ContextRow extends StatelessWidget {
  const ContextRow({
    super.key,
    required this.upNextTitle,
    required this.queueCount,
    required this.onOpenQueue,
    required this.disabled,
  });

  final String? upNextTitle;
  final int queueCount;
  final VoidCallback onOpenQueue;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    return SizedBox(
      height: contextRowHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
        child: Opacity(
          opacity: disabled ? 0.35 : 1,
          child: ChummePressable(
            onPressed: disabled ? null : onOpenQueue,
            focusShape: const StadiumBorder(),
            semanticLabel: upNextTitle != null
                ? 'Up next: $upNextTitle. ${queueSemanticLabel(queueCount)}'
                : 'Queue is empty. Add a song',
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
              decoration: ShapeDecoration(
                color: c.glassSurfaceStrong,
                shape: StadiumBorder(side: BorderSide(color: c.hairlineLight)),
              ),
              child: Row(
                spacing: ChummeSpace.s2,
                children: [
                  Icon(PhosphorIconsRegular.playlist, size: 18, color: c.textSecondary),
                  Text('Up next', style: t.labelMedium?.copyWith(color: c.textSecondary)),
                  Expanded(
                    child: Text(
                      upNextTitle ?? 'Queue is empty — add a song',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall?.copyWith(color: c.textPrimary),
                    ),
                  ),
                  if (queueCount > 0)
                    Container(
                      constraints: const BoxConstraints(minWidth: 22),
                      height: 22,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.surfaceCardHover,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Text(
                        '$queueCount',
                        style: t.labelSmall?.copyWith(color: c.textPrimary, letterSpacing: 0),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What a listener sees where a singer has the controls: queue access and one
/// obvious action. Once a request is out it can be cancelled. RN
/// `ListenerFooter`.
class ListenerFooter extends StatelessWidget {
  const ListenerFooter({
    super.key,
    required this.queueCount,
    required this.onOpenQueue,
    required this.hasRequestedSinger,
    required this.onRequestSing,
    required this.onCancelRequest,
    this.areaKey,
    this.queueKey,
    this.requestKey,
  });

  final int queueCount;
  final VoidCallback onOpenQueue;
  final bool hasRequestedSinger;
  final VoidCallback onRequestSing;
  final VoidCallback onCancelRequest;

  /// Spotlit by the first-run tour.
  final Key? areaKey;
  final Key? queueKey;
  final Key? requestKey;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    return Container(
      key: areaKey,
      constraints: const BoxConstraints(minHeight: 76),
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
      child: Row(
        spacing: ChummeSpace.s3,
        children: [
          Semantics(
            button: true,
            label: queueSemanticLabel(queueCount),
            excludeSemantics: true,
            onTap: onOpenQueue,
            child: GestureDetector(
              key: queueKey,
              behavior: HitTestBehavior.opaque,
              onTap: onOpenQueue,
              child: SizedBox.square(
                dimension: 44,
                child: Center(child: QueueIcon(count: queueCount)),
              ),
            ),
          ),
          Expanded(
            child: KeyedSubtree(
              key: requestKey,
              child: hasRequestedSinger
                  ? Row(
                      spacing: ChummeSpace.s3,
                      children: [
                        Expanded(
                          child: Semantics(
                            label: 'Request sent to the host',
                            excludeSemantics: true,
                            child: Row(
                              spacing: ChummeSpace.s2,
                              children: [
                                Icon(PhosphorIconsBold.clock, size: 16, color: c.textSecondary),
                                Flexible(
                                  child: Text(
                                    'Request sent',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.titleSmall?.copyWith(color: c.textSecondary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        ChummeButton(
                          label: 'Cancel',
                          variant: ChummeButtonVariant.secondary,
                          semanticLabel: 'Cancel request to sing',
                          onPressed: onCancelRequest,
                        ),
                      ],
                    )
                  : ChummeButton(
                      label: '✋ Request to Sing',
                      size: ChummeButtonSize.lg,
                      semanticLabel: 'Request to sing',
                      onPressed: onRequestSing,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The host's pending singer requests, opened from the status strip. In the
/// flow under the strip (it pushes the lyrics down instead of covering them),
/// and height-capped so a long list scrolls rather than eating the stage. RN
/// `SingerRequestPanel`.
class SingerRequestPanel extends StatelessWidget {
  const SingerRequestPanel({
    super.key,
    required this.requests,
    required this.onApprove,
    required this.onDeny,
  });

  final List<SingerRequest> requests;
  final ValueChanged<String> onApprove;
  final ValueChanged<String> onDeny;

  @override
  Widget build(BuildContext context) {
    if (requests.isEmpty) return const SizedBox.shrink();
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    return Semantics(
      label: 'Singer requests',
      container: true,
      // Approve and Deny stay buttons of their own.
      explicitChildNodes: true,
      child: Container(
        margin: const EdgeInsets.only(
          left: ChummeSpace.s4,
          right: ChummeSpace.s4,
          top: ChummeSpace.s2,
        ),
        padding: const EdgeInsets.all(ChummeSpace.s3),
        decoration: BoxDecoration(
          color: c.surfaceCard,
          borderRadius: BorderRadius.circular(ChummeRadius.md),
          border: Border.all(color: c.borderSubtle),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 156),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: requests.length,
            separatorBuilder: (_, _) => const SizedBox(height: ChummeSpace.s2),
            itemBuilder: (_, i) {
              final r = requests[i];
              return Row(
                spacing: ChummeSpace.s2,
                children: [
                  ChummeAvatar(name: r.userName, size: 32),
                  Expanded(
                    child: Text(
                      r.userName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall?.copyWith(color: c.textPrimary),
                    ),
                  ),
                  ChummeButton(
                    label: 'Deny',
                    size: ChummeButtonSize.sm,
                    variant: ChummeButtonVariant.secondary,
                    semanticLabel: 'Deny ${r.userName}',
                    onPressed: () => onDeny(r.userId),
                  ),
                  ChummeButton(
                    label: 'Approve',
                    size: ChummeButtonSize.sm,
                    semanticLabel: 'Approve ${r.userName}',
                    onPressed: () => onApprove(r.userId),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
