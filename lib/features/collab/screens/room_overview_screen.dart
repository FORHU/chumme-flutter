import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/dialogs.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/music_models.dart';
import '../data/studio_repository.dart';
import '../providers/studio_providers.dart';
import '../widgets/artwork.dart';
import '../widgets/options_sheet.dart';
import '../widgets/room_section_label.dart';
import '../widgets/share_invite_sheet.dart';
import 'song_list_screen.dart';

/// The room you've just started, before anyone sings: its invite code, the
/// songs, who's here, and Start singing. Port of RN
/// `app/(tabs)/collaboration/room-overview.tsx` + `RoomOverviewScreen`,
/// reworked as the last step of starting a room.
///
/// [songs] come from Start a room; Edit changes them here. Start singing tells
/// the room the first is the active song and opens the karaoke screen as the
/// host, the rest queued behind it.
///
/// A [roomId] of null (a preview) shows just you, with nothing to share or
/// start. Leaving as the owner closes the room for everyone, so that asks
/// first, for the back button and the back gesture alike; RN doesn't ask.
class RoomOverviewScreen extends ConsumerStatefulWidget {
  const RoomOverviewScreen({
    super.key,
    this.roomId,
    this.inviteCode,
    this.roomName,
    this.songs = const [],
  });

  final String? roomId;

  /// Set on private rooms.
  final String? inviteCode;
  final String? roomName;

  /// In play order.
  final List<Track> songs;

  @override
  ConsumerState<RoomOverviewScreen> createState() => _RoomOverviewScreenState();
}

class _RoomOverviewScreenState extends ConsumerState<RoomOverviewScreen> {
  late List<Track> _songs = widget.songs;
  bool _leaving = false;
  bool _starting = false;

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
    if (_leaving) return;
    if (_roomId.isEmpty) return context.pop();

    final owner = _isOwner(members);
    if (owner) {
      final ok = await showChummeConfirm(
        context,
        title: 'Close this room?',
        message: 'You started it, so leaving closes it for everyone.',
        confirmLabel: 'Close room',
        cancelLabel: 'Stay',
        destructive: true,
      );
      if (!ok || !mounted) return;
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

  Future<void> _editSongs() async {
    final picks = await pickSongs(context, _songs);
    if (picks != null && mounted) setState(() => _songs = picks);
  }

  Future<void> _start() async {
    if (_starting || _songs.isEmpty) return;
    setState(() => _starting = true);
    final first = _songs.first;
    // Best effort, like RN: the karaoke screen doesn't depend on the room
    // hearing it.
    try {
      await ref.read(studioSocketProvider).selectSong(studioId: _roomId, musicId: first.id);
    } on Object catch (e) {
      Log.warn('[RoomOverview] Failed to persist song selection via socket: $e');
    }
    if (!mounted) return;
    setState(() => _starting = false);
    await context.push(
      Routes.lyricsRecordingLocation(
        studioId: _roomId,
        songId: first.id,
        keyPassword: widget.inviteCode,
        // The first song is the active one; the rest queue behind it.
        queueSongIds: [for (final t in _songs.skip(1)) t.id],
      ),
    );
  }

  void _share() => showShareInviteSheet(
    context,
    inviteUrl: studioInviteUrl(_roomId, inviteCode: widget.inviteCode),
    inviteCode: widget.inviteCode,
  );

  void _options(List<StudioMember> members, String title) {
    final owner = _isOwner(members);
    showOptionsSheet(
      context,
      title: title,
      subtitle: _isPrivate ? 'Private room' : 'Public room',
      actions: [
        SheetAction(
          icon: PhosphorIconsRegular.clockCounterClockwise,
          label: 'My recordings',
          onPressed: () => context.push(Routes.myRecordings),
        ),
        SheetAction(
          icon: PhosphorIconsRegular.signOut,
          label: owner ? 'Close room' : 'Leave room',
          destructive: true,
          onPressed: () => _back(members),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final members = _members();
    final owner = _isOwner(members);
    final hasRoom = _roomId.isNotEmpty;
    final name = widget.roomName?.trim().isNotEmpty == true
        ? widget.roomName!.trim()
        : (_isPrivate ? 'Private room' : 'Public room');

    return PopScope(
      // The back gesture asks too: leaving may close the room.
      canPop: !hasRoom,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back(members);
      },
      child: Scaffold(
        body: ChummeAmbientBackground(
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ChummeSpace.s4,
                    ChummeSpace.s4,
                    ChummeSpace.s4,
                    ChummeSpace.s5,
                  ),
                  child: Row(
                    spacing: ChummeSpace.s2,
                    children: [
                      ChummeIconButton(
                        semanticLabel: hasRoom ? 'Leave room' : 'Go back',
                        onPressed: _leaving ? null : () => _back(members),
                        icon: const Icon(PhosphorIconsBold.caretLeft),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.titleMedium?.copyWith(fontSize: ChummeType.subtitle),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              spacing: 4,
                              children: [
                                Icon(
                                  _isPrivate ? PhosphorIconsBold.lock : PhosphorIconsBold.globe,
                                  size: 12,
                                  color: c.textMuted,
                                ),
                                Flexible(
                                  child: Text(
                                    [
                                      _isPrivate ? 'Private' : 'Public',
                                      if (owner) "You're hosting",
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.bodySmall?.copyWith(
                                      color: c.textMuted,
                                      fontSize: ChummeType.bodySm,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      ChummeIconButton(
                        semanticLabel: 'Room options',
                        onPressed: _leaving ? null : () => _options(members, name),
                        icon: const Icon(PhosphorIconsBold.dotsThree),
                      ),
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
                        ChummeSpace.s4,
                        0,
                        ChummeSpace.s4,
                        ChummeSpace.s4,
                      ),
                      children: [
                        if (hasRoom) ...[
                          _InviteCard(code: widget.inviteCode, onShare: _share),
                          const SizedBox(height: ChummeSpace.s4),
                        ],
                        _Songs(songs: _songs, onEdit: _editSongs),
                        const SizedBox(height: ChummeSpace.s5),
                        _People(
                          members: members,
                          meId: ref.watch(currentUserProvider)?.id,
                          meHosting: owner,
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ChummeSpace.s4,
                    ChummeSpace.s4,
                    ChummeSpace.s4,
                    ChummeSpace.s4,
                  ),
                  child: Column(
                    spacing: 10,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: ChummeButton(
                          size: ChummeButtonSize.lg,
                          label: 'Start singing',
                          loading: _starting,
                          onPressed: hasRoom && _songs.isNotEmpty && !_leaving ? _start : null,
                        ),
                      ),
                      if (_songs.isEmpty || (hasRoom && owner))
                        Text(
                          _songs.isEmpty
                              ? 'Pick a song to start singing'
                              : 'Leaving closes the room for everyone',
                          textAlign: TextAlign.center,
                          style: t.bodySmall?.copyWith(
                            color: c.textMuted,
                            fontSize: ChummeType.bodySm,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The invite, right on screen: a private room's code to read out or copy,
/// and the link for any room.
class _InviteCard extends StatefulWidget {
  const _InviteCard({required this.code, required this.onShare});

  final String? code;
  final VoidCallback onShare;

  @override
  State<_InviteCard> createState() => _InviteCardState();
}

class _InviteCardState extends State<_InviteCard> {
  static const _copiedFor = Duration(seconds: 2);

  bool _copied = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    unawaited(HapticFeedback.lightImpact());
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(_copiedFor, () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final code = widget.code;
    final hasCode = code != null && code.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(ChummeSpace.s5),
      decoration: BoxDecoration(
        color: c.brandPrimary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.brandPrimary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ChummeSpace.s4,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Invite friends',
                  style: t.titleSmall?.copyWith(fontSize: ChummeType.subtitle),
                ),
              ),
              Text(
                hasCode ? "They'll need this code to join" : 'Anyone with the link can join',
                style: t.bodySmall?.copyWith(color: c.textSecondary, fontSize: ChummeType.bodySm),
              ),
            ],
          ),
          if (hasCode)
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Semantics(
                    // Spelled out, so it's read as characters, not a word.
                    label: 'Room code ${code.split('').join(' ')}',
                    excludeSemantics: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        code,
                        style: t.displaySmall?.copyWith(
                          fontSize: ChummeType.displayLg,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 6,
                        ),
                      ),
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  label: _copied ? 'Code copied' : 'Copy room code',
                  excludeSemantics: true,
                  onTap: () => _copy(code),
                  child: Material(
                    color: ChummePalette.transparent,
                    shape: StadiumBorder(
                      side: BorderSide(color: c.textPrimary.withValues(alpha: 0.2)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _copy(code),
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            Icon(
                              _copied ? PhosphorIconsBold.check : PhosphorIconsBold.copy,
                              size: 16,
                              color: c.textPrimary,
                            ),
                            Text(
                              _copied ? 'Copied' : 'Copy',
                              style: t.labelLarge?.copyWith(fontSize: ChummeType.body),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          Semantics(
            button: true,
            label: 'Share invite link',
            excludeSemantics: true,
            onTap: widget.onShare,
            child: Material(
              color: c.textPrimary.withValues(alpha: 0.10),
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: widget.onShare,
                child: SizedBox(
                  height: 48,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: ChummeSpace.s2,
                    children: [
                      Icon(PhosphorIconsBold.shareNetwork, size: 18, color: c.textPrimary),
                      Text(
                        'Share invite link',
                        style: t.labelLarge?.copyWith(fontSize: ChummeType.body),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The songs in play order, or a prompt to pick some.
class _Songs extends StatelessWidget {
  const _Songs({required this.songs, required this.onEdit});

  final List<Track> songs;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    Widget row(Track song, int i) {
      final first = i == 0;
      final place = switch (i) {
        0 => 'plays first',
        1 => 'up next',
        _ => '#${i + 1} in the queue',
      };
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.textPrimary.withValues(alpha: first ? 0.04 : 0.02),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          spacing: 12,
          children: [
            Artwork(imageUrl: song.coverUrl, size: 48, radius: 10, fallbackKey: song.title),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.titleSmall?.copyWith(
                      fontSize: ChummeType.body,
                      color: first ? c.textPrimary : c.textSecondary,
                    ),
                  ),
                  Text(
                    [if (song.artistLabel.isNotEmpty) song.artistLabel, place].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySmall?.copyWith(
                      color: first ? c.textSecondary : c.textMuted,
                      fontSize: ChummeType.bodySm,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ChummeSpace.s2,
      children: [
        Row(
          children: [
            Expanded(child: RoomSectionLabel('SONGS · ${songs.length}')),
            if (songs.isNotEmpty)
              TextButton(
                onPressed: onEdit,
                style: TextButton.styleFrom(
                  foregroundColor: c.brandPrimary,
                  minimumSize: const Size(44, 44),
                ),
                child: const Text('Edit', semanticsLabel: 'Edit songs'),
              ),
          ],
        ),
        if (songs.isEmpty)
          Semantics(
            button: true,
            label: 'Pick songs',
            excludeSemantics: true,
            onTap: onEdit,
            child: Material(
              color: c.textPrimary.withValues(alpha: 0.03),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: c.textPrimary.withValues(alpha: 0.12)),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onEdit,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    spacing: 12,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: c.brandPrimary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(PhosphorIconsBold.plus, size: 22, color: c.brandPrimary),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(
                              'Pick songs',
                              style: t.titleSmall?.copyWith(fontSize: ChummeType.body),
                            ),
                            Text(
                              'First pick plays first',
                              style: t.bodySmall?.copyWith(
                                color: c.textSecondary,
                                fontSize: ChummeType.bodySm,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        else
          for (final (i, song) in songs.indexed) row(song, i),
      ],
    );
  }
}

/// Who's here: overlapping avatars and their names.
class _People extends StatelessWidget {
  const _People({required this.members, required this.meId, required this.meHosting});

  final List<StudioMember> members;
  final String? meId;

  /// Whether "You" is the host, to say so.
  final bool meHosting;

  static const _maxAvatars = 4;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    // You first.
    final ordered = [...members.where((m) => m.id == meId), ...members.where((m) => m.id != meId)];
    final names = [
      for (final m in ordered) m.id == meId ? (meHosting ? 'You (host)' : 'You') : m.name,
    ];
    final summary = switch (names.length) {
      0 => '',
      1 => names.first,
      2 => '${names[0]} and ${names[1]}',
      3 => '${names[0]}, ${names[1]} and ${names[2]}',
      final n => '${names[0]}, ${names[1]} and ${n - 2} others',
    };
    final shown = ordered.take(_maxAvatars).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        RoomSectionLabel('IN THE ROOM · ${members.length}'),
        Row(
          spacing: 12,
          children: [
            ExcludeSemantics(
              child: SizedBox(
                width: 40 + (shown.length - 1) * 30,
                height: 40,
                child: Stack(
                  children: [
                    for (final (i, m) in shown.indexed)
                      Positioned(
                        left: i * 30,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: c.bgApp, width: 2),
                          ),
                          child: ChummeAvatar(src: m.avatarUrl, name: m.name, size: 36),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Text(
                summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: ChummeType.body),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
