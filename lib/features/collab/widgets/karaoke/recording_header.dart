import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/studio_events.dart';
import '../artwork.dart';
import '../share_invite_sheet.dart';

const recordingHeaderHeight = 56.0;

/// One-row header. In stage mode the art, title, help and ⋯ fade out but keep
/// their space (nothing shifts), and a visible "Show" handle takes the place of
/// help and ⋯, on the far side from Back. RN `RecordingHeader`.
class RecordingHeader extends StatefulWidget {
  const RecordingHeader({
    super.key,
    required this.songTitle,
    required this.artist,
    required this.connected,
    required this.participants,
    required this.onBack,
    required this.onPreview,
    required this.isPreviewing,
    required this.canPreview,
    required this.stageMode,
    required this.lockActions,
    required this.onRestoreChrome,
    required this.compact,
    this.coverUrl,
    this.inviteCode,
    this.studioId,
    this.onDeleteLastTake,
    this.onShowTutorial,
    this.liveBadgeKey,
    this.menuButtonKey,
  });

  final String songTitle;
  final String artist;
  final String? coverUrl;
  final bool connected;
  final List<RoomParticipant> participants;
  final VoidCallback onBack;
  final String? inviteCode;
  final String? studioId;
  final VoidCallback onPreview;
  final bool isPreviewing;

  /// Preview lives in ⋯ only for the host once a take exists.
  final bool canPreview;
  final VoidCallback? onDeleteLastTake;
  final VoidCallback? onShowTutorial;

  /// Spotlit by the tutorial.
  final Key? liveBadgeKey;
  final Key? menuButtonKey;

  /// Recording with the chrome hidden: only Back, LIVE and the Show handle
  /// remain.
  final bool stageMode;

  /// A take or countdown is running: help and ⋯ are dimmed and disabled.
  final bool lockActions;
  final VoidCallback onRestoreChrome;

  /// A small screen: drop the artist line and the avatars.
  final bool compact;

  @override
  State<RecordingHeader> createState() => _RecordingHeaderState();
}

class _RecordingHeaderState extends State<RecordingHeader> {
  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final width = MediaQuery.sizeOf(context).width;
    final count = widget.participants.length;
    final showAvatars = width >= 360 && !widget.compact && count > 0 && !widget.stageMode;
    final fade = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final stage = widget.stageMode;

    Widget chrome(Widget child) => ExcludeSemantics(
      excluding: stage,
      child: IgnorePointer(
        ignoring: stage,
        child: AnimatedOpacity(opacity: stage ? 0 : 1, duration: fade, child: child),
      ),
    );

    final live = Semantics(
      button: true,
      enabled: !widget.lockActions,
      label:
          '${widget.connected ? 'Live' : 'Reconnecting'}. $count ${count == 1 ? 'person' : 'people'} in room',
      hint: widget.lockActions ? null : 'Shows who is in this room',
      excludeSemantics: true,
      onTap: widget.lockActions ? null : _showParticipants,
      child: GestureDetector(
        key: widget.liveBadgeKey,
        behavior: HitTestBehavior.opaque,
        onTap: widget.lockActions ? null : _showParticipants,
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: ChummeSpace.s1,
            children: [
              // The live badge pulses its own dot; when the connection is down,
              // a still grey one says so (RN has a separate dot for this).
              ChummeBadge(
                label: 'LIVE $count',
                tone: widget.connected ? ChummeBadgeTone.live : ChummeBadgeTone.neutral,
                icon: widget.connected
                    ? null
                    : Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: c.fog700),
                      ),
              ),
              if (showAvatars)
                SizedBox(
                  width: 22 + (widget.participants.take(3).length - 1) * 14,
                  height: 22,
                  child: Stack(
                    children: [
                      for (final (i, p) in widget.participants.take(3).indexed)
                        Positioned(
                          left: i * 14.0,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: c.bgApp),
                            ),
                            child: ChummeAvatar(src: p.avatarUrl, name: p.name, size: 22),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    return SizedBox(
      height: recordingHeaderHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
        child: Row(
          spacing: ChummeSpace.s2,
          children: [
            ChummeIconButton(
              semanticLabel: 'Leave recording session',
              onPressed: widget.onBack,
              icon: const Icon(PhosphorIconsBold.caretLeft),
            ),
            Expanded(
              child: chrome(
                Row(
                  spacing: ChummeSpace.s2,
                  children: [
                    Artwork(
                      imageUrl: widget.coverUrl,
                      size: 36,
                      radius: ChummeRadius.sm,
                      fallbackKey: widget.songTitle,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            widget.songTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.titleSmall,
                          ),
                          if (!widget.compact)
                            Text(
                              widget.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.bodySmall?.copyWith(
                                fontSize: ChummeType.caption,
                                color: c.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            live,
            // Room for help and ⋯, 48dp each with the tap padding the theme
            // asks for, and the gap between.
            SizedBox(
              width: 48 * 2 + ChummeSpace.s2,
              height: 48,
              child: Stack(
                alignment: Alignment.centerRight,
                children: [
                  chrome(
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      spacing: ChummeSpace.s2,
                      children: [
                        if (widget.onShowTutorial != null)
                          ChummeIconButton(
                            semanticLabel: 'Replay tutorial',
                            onPressed: widget.lockActions ? null : widget.onShowTutorial,
                            icon: const Icon(PhosphorIconsBold.question),
                          ),
                        KeyedSubtree(
                          key: widget.menuButtonKey,
                          child: ChummeIconButton(
                            semanticLabel: 'Room options',
                            onPressed: widget.lockActions ? null : _showMenu,
                            icon: const Icon(PhosphorIconsBold.dotsThree),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // The restore handle: the same slot as help and ⋯, so it's
                  // always clear of Back.
                  ExcludeSemantics(
                    excluding: !stage,
                    child: IgnorePointer(
                      ignoring: !stage,
                      child: AnimatedOpacity(
                        opacity: stage ? 1 : 0,
                        duration: fade,
                        child: _ShowHandle(onPressed: widget.onRestoreChrome),
                      ),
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

  void _showParticipants() {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) => ParticipantsSheet(participants: widget.participants),
      ),
    );
  }

  void _showMenu() {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (dialogContext) => _ActionsMenu(
          participantCount: widget.participants.length,
          canPreview: widget.canPreview,
          isPreviewing: widget.isPreviewing,
          onPreview: widget.onPreview,
          onDeleteLastTake: widget.onDeleteLastTake,
          onShowParticipants: _showParticipants,
          inviteCode: widget.inviteCode,
          studioId: widget.studioId,
          // The share sheet needs a context that outlives the dialog.
          shareContext: context,
        ),
      ),
    );
  }
}

class _ShowHandle extends StatelessWidget {
  const _ShowHandle({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return ChummePressable(
      onPressed: onPressed,
      focusShape: const StadiumBorder(),
      semanticLabel: 'Show controls',
      child: Container(
        height: 44,
        constraints: const BoxConstraints(minWidth: 88),
        padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s3),
        decoration: ShapeDecoration(
          color: c.glassSurfaceStrong,
          shape: StadiumBorder(side: BorderSide(color: c.hairlineLight)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: ChummeSpace.s1,
          children: [
            Icon(PhosphorIconsBold.caretDown, size: 16, color: c.textPrimary),
            Text('Show', style: t.labelMedium?.copyWith(color: c.textPrimary)),
          ],
        ),
      ),
    );
  }
}

/// The ⋯ menu: preview (host), delete the last take (host), participants,
/// share, the room code. RN `RecordingActionsMenu`.
class _ActionsMenu extends StatefulWidget {
  const _ActionsMenu({
    required this.participantCount,
    required this.canPreview,
    required this.isPreviewing,
    required this.onPreview,
    required this.onShowParticipants,
    required this.shareContext,
    this.onDeleteLastTake,
    this.inviteCode,
    this.studioId,
  });

  final int participantCount;
  final bool canPreview;
  final bool isPreviewing;
  final VoidCallback onPreview;
  final VoidCallback? onDeleteLastTake;
  final VoidCallback onShowParticipants;
  final String? inviteCode;
  final String? studioId;
  final BuildContext shareContext;

  @override
  State<_ActionsMenu> createState() => _ActionsMenuState();
}

class _ActionsMenuState extends State<_ActionsMenu> {
  bool _codeCopied = false;

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.inviteCode!));
    if (!mounted) return;
    setState(() => _codeCopied = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _codeCopied = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final code = widget.inviteCode;
    final hasCode = code != null && code.isNotEmpty;

    Widget item({
      required IconData icon,
      required String title,
      required VoidCallback? onTap,
      String? subtitle,
      Widget? leading,
      Widget? body,
      String? semanticLabel,
      bool last = false,
      Color? color,
    }) {
      return Semantics(
        button: true,
        label: semanticLabel ?? title,
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              border: last ? null : Border(bottom: BorderSide(color: c.hairlineFaint)),
            ),
            child: Row(
              spacing: 14,
              children: [
                leading ?? Icon(icon, size: 22, color: color ?? c.brandPrimary),
                Expanded(
                  child:
                      body ??
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: t.titleSmall?.copyWith(color: color ?? c.textPrimary)),
                          if (subtitle != null)
                            Text(
                              subtitle,
                              style: t.bodySmall?.copyWith(
                                fontSize: 12,
                                color: c.textPrimary.withValues(alpha: 0.5),
                              ),
                            ),
                        ],
                      ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    void then(VoidCallback action) {
      Navigator.of(context).pop();
      action();
    }

    return Dialog(
      backgroundColor: c.surfaceCard,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ChummeRadius.md)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.canPreview)
              item(
                icon: PhosphorIconsBold.playCircle,
                title: 'Preview',
                semanticLabel: widget.isPreviewing ? 'Preparing preview' : 'Preview recording',
                leading: widget.isPreviewing
                    ? SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2, color: c.brandPrimary),
                      )
                    : null,
                onTap: widget.isPreviewing ? null : () => then(widget.onPreview),
              ),
            if (widget.onDeleteLastTake != null)
              item(
                icon: PhosphorIconsBold.arrowUUpLeft,
                title: 'Delete last take',
                semanticLabel: 'Delete last take. Keeps your earlier takes',
                onTap: () => then(widget.onDeleteLastTake!),
              ),
            item(
              icon: PhosphorIconsBold.users,
              title: 'Participants (${widget.participantCount})',
              semanticLabel: 'Participants, ${widget.participantCount} in room',
              onTap: () => then(widget.onShowParticipants),
            ),
            if (widget.studioId != null)
              item(
                icon: PhosphorIconsBold.shareNetwork,
                title: 'Share Room',
                subtitle: hasCode ? 'Send an invite link & code' : 'Send an invite link',
                semanticLabel:
                    'Share room. ${hasCode ? 'Sends an invite link and room code' : 'Sends an invite link'}',
                onTap: () {
                  final studioId = widget.studioId!;
                  Navigator.of(context).pop();
                  if (!widget.shareContext.mounted) return;
                  unawaited(
                    showShareInviteSheet(
                      widget.shareContext,
                      inviteUrl: studioInviteUrl(studioId, inviteCode: code),
                      inviteCode: code,
                    ),
                  );
                },
              ),
            if (hasCode)
              item(
                icon: PhosphorIconsBold.key,
                title: _codeCopied ? 'Code Copied!' : 'Room Code',
                semanticLabel: _codeCopied
                    ? 'Room code copied'
                    : 'Room code $code. Copy to clipboard',
                onTap: _copyCode,
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_codeCopied ? 'Code Copied!' : 'Room Code', style: t.titleSmall),
                    Text(
                      code,
                      style: t.titleLarge?.copyWith(
                        fontSize: 18,
                        color: c.brandPrimary,
                        letterSpacing: 3,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            item(
              icon: PhosphorIconsBold.x,
              title: 'Cancel',
              semanticLabel: 'Close menu',
              color: c.textPrimary.withValues(alpha: 0.5),
              last: true,
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Who is in the room. RN `ParticipantsSheet`.
class ParticipantsSheet extends StatelessWidget {
  const ParticipantsSheet({super.key, required this.participants});

  final List<RoomParticipant> participants;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'In This Room (${participants.length})',
                  style: t.titleLarge?.copyWith(fontSize: 18),
                ),
              ),
              const SizedBox(height: 16),
              if (participants.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: Column(
                      spacing: 12,
                      children: [
                        Icon(
                          PhosphorIconsRegular.users,
                          size: 40,
                          color: c.textPrimary.withValues(alpha: 0.3),
                        ),
                        Text(
                          'No one else is here yet',
                          style: t.bodyMedium?.copyWith(color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: participants.length,
                    itemBuilder: (_, i) {
                      final p = participants[i];
                      return Semantics(
                        label: '${p.name}${p.isRecording ? ', recording' : ''}',
                        excludeSemantics: true,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            spacing: 12,
                            children: [
                              ChummeAvatar(src: p.avatarUrl, name: p.name, size: 40),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.name,
                                      style: t.titleSmall?.copyWith(fontWeight: FontWeight.w500),
                                    ),
                                    if (p.isRecording)
                                      Row(
                                        spacing: 4,
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: const BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: ChummePalette.coral400,
                                            ),
                                          ),
                                          Text(
                                            'Recording',
                                            style: t.labelSmall?.copyWith(
                                              color: ChummePalette.coral400,
                                              letterSpacing: 0,
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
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
