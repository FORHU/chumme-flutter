import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/studio_repository.dart';
import '../providers/studio_providers.dart';
import '../widgets/share_invite_sheet.dart';

enum _Tab { overview, participants }

/// The room you're in, before the song starts: who's here, pick a song, share
/// the invite. Port of RN `app/(tabs)/collaboration/room-overview.tsx` +
/// `RoomOverviewScreen`.
///
/// A [roomId] of null (the Collab hub's preview) shows just you. Leaving as the
/// owner closes the room for everyone, so that asks first; RN doesn't.
///
/// Not ported: Recordings (the screen isn't built) and Chat (a placeholder in
/// RN too).
class RoomOverviewScreen extends ConsumerStatefulWidget {
  const RoomOverviewScreen({super.key, this.roomId, this.inviteCode});

  final String? roomId;

  /// Set on private rooms.
  final String? inviteCode;

  @override
  ConsumerState<RoomOverviewScreen> createState() => _RoomOverviewScreenState();
}

class _RoomOverviewScreenState extends ConsumerState<RoomOverviewScreen> {
  _Tab _tab = _Tab.overview;
  bool _leaving = false;

  bool get _isPrivate => widget.inviteCode != null && widget.inviteCode!.isNotEmpty;
  String get _roomId => widget.roomId ?? '';

  List<StudioMember> _members() {
    final loaded = _roomId.isEmpty ? null : ref.watch(studioMembersProvider(_roomId)).value;
    if (loaded != null && loaded.isNotEmpty) return loaded;
    // Shown while the list loads, and if it can't: at least you're here.
    final me = ref.watch(currentUserProvider);
    return [
      StudioMember(
        id: me?.id ?? 'me',
        name: me == null ? 'You' : (me.username.isNotEmpty ? me.username : 'You'),
        role: StudioRole.producer,
        avatarUrl: me?.avatarUrl,
      ),
    ];
  }

  bool _isOwner(List<StudioMember> members) {
    final me = ref.read(currentUserProvider);
    return members.any((m) => m.id == me?.id && m.role == StudioRole.producer);
  }

  Future<void> _back(List<StudioMember> members) async {
    if (_roomId.isEmpty) return context.pop();

    final owner = _isOwner(members);
    if (owner) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Close this room?'),
          content: const Text('You started it, so leaving closes it for everyone.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Stay'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Close room', style: TextStyle(color: ChummePalette.coral400)),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }

    setState(() => _leaving = true);
    final socket = ref.read(studioSocketProvider);
    final repo = ref.read(studioRepositoryProvider);
    try {
      if (owner) {
        await socket.close(_roomId);
        await repo.close(_roomId);
      } else {
        await socket.leave(_roomId);
        await repo.leave(_roomId);
      }
    } on Object catch (e) {
      // Leave anyway, like RN: the server drops idle members itself.
      Log.warn('[RoomOverview] Error leaving/closing studio: $e');
    }
    if (mounted) context.go(Routes.collab);
  }

  void _share() => showShareInviteSheet(
    context,
    inviteUrl: studioInviteUrl(_roomId, inviteCode: widget.inviteCode),
    inviteCode: widget.inviteCode,
  );

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final members = _members();

    final (roomIcon, roomTone, roomLabel) = _isPrivate
        ? (PhosphorIconsFill.lock, ChummePalette.gold400, 'Private Room')
        : (PhosphorIconsFill.globe, ChummePalette.mint400, 'Public Room');

    return Scaffold(
      body: ChummeAmbientBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ChummeSpace.s5,
                  ChummeSpace.s2,
                  ChummeSpace.s5,
                  ChummeSpace.s5,
                ),
                child: Row(
                  children: [
                    ChummeIconButton(
                      size: 40,
                      semanticLabel: 'Go back',
                      onPressed: _leaving ? null : () => _back(members),
                      icon: const Icon(PhosphorIconsBold.caretLeft),
                    ),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: ChummeSpace.s2,
                        children: [
                          Icon(roomIcon, size: 18, color: roomTone),
                          Text(
                            roomLabel,
                            style: t.titleSmall?.copyWith(
                              color: _isPrivate ? ChummePalette.gold400 : c.brandPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Keeps the title centred.
                    const SizedBox(width: 40),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  color: c.brandPrimary,
                  onRefresh: () async {
                    if (_roomId.isEmpty) return;
                    ref.invalidate(studioMembersProvider(_roomId));
                    await ref
                        .read(studioMembersProvider(_roomId).future)
                        .then<void>((_) {}, onError: (_) {});
                  },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      ChummeSpace.s5,
                      0,
                      ChummeSpace.s5,
                      ChummeSpace.s7,
                    ),
                    children: [
                      _StatusCard(count: members.length),
                      const SizedBox(height: ChummeSpace.s6),
                      _Tabs(
                        selected: _tab,
                        participants: members.length,
                        onSelected: (tab) => setState(() => _tab = tab),
                      ),
                      const SizedBox(height: ChummeSpace.s7),
                      if (_tab == _Tab.overview)
                        _Overview(
                          canShare: _roomId.isNotEmpty,
                          onSelectSong: () => context.push(
                            Routes.collabSongListLocation(
                              roomId: widget.roomId,
                              inviteCode: widget.inviteCode,
                            ),
                          ),
                          onRecordings: () => ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Recordings are coming soon.')),
                          ),
                          onShare: _share,
                        )
                      else
                        for (final m in members) _ParticipantRow(member: m),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(ChummeSpace.s6),
      decoration: BoxDecoration(
        color: chumme.fills.brandBtn.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: ChummePalette.pinkLegacy.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ROOM STATUS',
                  style: t.labelSmall?.copyWith(color: c.textMuted, fontSize: 12, letterSpacing: 1),
                ),
                const SizedBox(height: ChummeSpace.s2),
                Row(
                  spacing: ChummeSpace.s2,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: ChummePalette.mint400,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Flexible(
                      child: Text(
                        'Active • Waiting',
                        style: t.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: ChummeSpace.s3),
          Semantics(
            label: '$count in the room',
            excludeSemantics: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: c.textPrimary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                spacing: 6,
                children: [
                  const Icon(PhosphorIconsRegular.users, size: 16, color: ChummePalette.slate200),
                  Text('$count', style: t.labelLarge),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.selected, required this.participants, required this.onSelected});

  final _Tab selected;
  final int participants;
  final ValueChanged<_Tab> onSelected;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;

    Widget tab(_Tab value, String label) {
      final active = selected == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: active,
          label: value == _Tab.participants ? 'Participants, $participants' : label,
          excludeSemantics: true,
          child: Material(
            color: active ? chumme.fills.brandBtn.withValues(alpha: 0.8) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onSelected(value),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: Text(
                    label,
                    style: t.labelLarge?.copyWith(
                      fontSize: 14,
                      color: active ? c.textPrimary : c.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.textPrimary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          tab(_Tab.overview, 'Overview'),
          tab(_Tab.participants, 'Participants ($participants)'),
        ],
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({
    required this.canShare,
    required this.onSelectSong,
    required this.onRecordings,
    required this.onShare,
  });

  final bool canShare;
  final VoidCallback onSelectSong;
  final VoidCallback onRecordings;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;

    Widget sectionHeader(String title, [String? subtitle]) => Padding(
      padding: const EdgeInsets.only(bottom: ChummeSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Semantics(header: true, child: Text(title, style: t.titleMedium)),
          if (subtitle != null) Text(subtitle, style: t.bodyMedium?.copyWith(color: c.textMuted)),
        ],
      ),
    );

    Widget action(IconData icon, String label, VoidCallback? onTap) => Expanded(
      child: Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        excludeSemantics: true,
        child: Opacity(
          opacity: onTap == null ? 0.4 : 1,
          child: Material(
            color: c.textPrimary.withValues(alpha: 0.03),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: c.textPrimary.withValues(alpha: 0.08)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(ChummeSpace.s5),
                child: Column(
                  spacing: ChummeSpace.s3,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: ChummePalette.pinkLegacy.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 24, color: c.pink500),
                    ),
                    Text(label, style: t.labelLarge?.copyWith(fontSize: 14)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionHeader('Picked Songs', 'Tap a song to start singing'),
        Semantics(
          button: true,
          label: 'Choose a song',
          hint: 'Select songs to start singing',
          excludeSemantics: true,
          child: CustomPaint(
            foregroundPainter: _DashedBorder(
              color: c.textPrimary.withValues(alpha: 0.1),
              radius: 20,
            ),
            child: Material(
              color: c.textPrimary.withValues(alpha: 0.02),
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onSelectSong,
                child: Padding(
                  padding: const EdgeInsets.all(ChummeSpace.s7),
                  child: Row(
                    spacing: ChummeSpace.s4,
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: chumme.fills.brandBtn.withValues(alpha: 0.5),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(PhosphorIconsFill.musicNotes, size: 24, color: c.textPrimary),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Text('Choose a Song', style: t.titleSmall),
                            Text(
                              'Select songs to start singing',
                              style: t.bodySmall?.copyWith(color: c.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: ChummeSpace.s7),
        sectionHeader('Quick Actions'),
        // Public rooms need an invite link too: only the room code is
        // private-only, so sharing needs a real room, not a code.
        Row(
          spacing: ChummeSpace.s3,
          children: [
            action(PhosphorIconsRegular.clockCounterClockwise, 'Recordings', onRecordings),
            action(PhosphorIconsRegular.shareNetwork, 'Share Invite', canShare ? onShare : null),
          ],
        ),
      ],
    );
  }
}

class _ParticipantRow extends StatelessWidget {
  const _ParticipantRow({required this.member});

  final StudioMember member;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final role = member.role.name;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.hairlineFaint)),
      ),
      child: Row(
        spacing: 12,
        children: [
          ChummeAvatar(src: member.avatarUrl, name: member.name, size: 40),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  member.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleSmall,
                ),
                Text(
                  '${role[0].toUpperCase()}${role.substring(1)}',
                  style: t.bodySmall?.copyWith(color: c.textMuted),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: ChummePalette.green400.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Ready',
              style: t.labelMedium?.copyWith(color: ChummePalette.mint400, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// A dashed rounded outline: the "drop a song here" look of the Choose a Song
/// card.
class _DashedBorder extends CustomPainter {
  _DashedBorder({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const dash = 6.0;
    const gap = 4.0;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        canvas.drawPath(metric.extractPath(d, (d + dash).clamp(0, metric.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color || old.radius != radius;
}
