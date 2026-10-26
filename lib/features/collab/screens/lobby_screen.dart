import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/auth/auth_session.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/toast.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/studio_repository.dart';
import '../providers/studio_providers.dart';
import '../widgets/artwork.dart';

enum LobbyRole {
  admin,
  singer,
  listener;

  static LobbyRole parse(String? raw) => switch (raw) {
    'singer' => singer,
    'listener' => listener,
    _ => admin,
  };

  static LobbyRole of(StudioRole role) => switch (role) {
    StudioRole.producer => admin,
    StudioRole.singer => singer,
    StudioRole.listener => listener,
  };

  String get label => switch (this) {
    admin => 'Admin',
    singer => 'Singer',
    listener => 'Listener',
  };

  IconData get icon => switch (this) {
    admin => PhosphorIconsRegular.crown,
    singer => PhosphorIconsRegular.microphone,
    listener => PhosphorIconsRegular.headphones,
  };
}

class _Participant {
  const _Participant({
    required this.id,
    required this.name,
    required this.role,
    required this.isMuted,
    required this.isReady,
    this.avatarUrl,
  });

  final String id;
  final String name;
  final String? avatarUrl;
  final LobbyRole role;
  final bool isMuted;
  final bool isReady;
}

/// The waiting room for a song: the cover, who's here and ready, and the
/// controls for your role. Port of RN `app/(tabs)/collaboration/lobby.tsx` +
/// `CollabLobbyScreenContent`.
///
/// The member list is real. Ready, muted and removed are local to this screen,
/// as in RN, where the lobby is still a stand-in: none of it reaches the
/// server. Start Session counts down 3-2-1, then has nowhere to go: RN sends it
/// to `active-singing`, a stand-in that isn't ported. (The karaoke screen is
/// RN's `lyrics-recording`, which the song list and Room Browser open directly.)
class LobbyScreen extends ConsumerStatefulWidget {
  const LobbyScreen({
    super.key,
    this.roomId,
    required this.songTitle,
    required this.artist,
    required this.coverArt,
    this.isPrivate = false,
    this.inviteCode,
    this.userRole = LobbyRole.admin,
  });

  final String? roomId;
  final String songTitle;
  final String artist;
  final String coverArt;
  final bool isPrivate;
  final String? inviteCode;
  final LobbyRole userRole;

  @override
  ConsumerState<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends ConsumerState<LobbyScreen> {
  final Set<String> _muted = {};
  final Set<String> _removed = {};
  late bool _ready = widget.userRole == LobbyRole.admin;
  bool _membersOpen = false;
  int? _countdown;
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _startCountdown() {
    if (_countdown != null) return;
    setState(() => _countdown = 3);
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      final next = (_countdown ?? 0) - 1;
      if (next > 0) return setState(() => _countdown = next);
      // 0 shows the note for a beat. Then, with no singing screen to go to,
      // say so and reset.
      timer.cancel();
      setState(() => _countdown = 0);
      Future<void>.delayed(const Duration(milliseconds: 800), () {
        if (!mounted) return;
        setState(() => _countdown = null);
        showChummeToast(context, 'The singing session isn’t available in this build yet.');
      });
    });
  }

  List<_Participant> _participants() {
    final me = ref.watch(currentUserProvider);
    final roomId = widget.roomId ?? '';
    final loaded = roomId.isEmpty ? null : ref.watch(studioMembersProvider(roomId)).value;

    final members = loaded != null && loaded.isNotEmpty
        ? loaded
        : [
            StudioMember(
              id: me?.id ?? 'me',
              name: me?.username.isNotEmpty == true ? me!.username : 'You',
              role: StudioRole.producer,
              avatarUrl: me?.avatarUrl,
            ),
          ];

    return [
      for (final m in members)
        if (!_removed.contains(m.id))
          _Participant(
            id: m.id,
            name: m.id == me?.id ? 'You' : m.name,
            avatarUrl: m.avatarUrl,
            // Your own role is the one you arrived with.
            role: m.id == me?.id ? widget.userRole : LobbyRole.of(m.role),
            isMuted: _muted.contains(m.id),
            isReady: m.id == me?.id ? _ready : true,
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final me = ref.watch(currentUserProvider);
    final participants = _participants();
    final singers = participants.where((p) => p.role != LobbyRole.listener).toList();
    final listeners = participants.where((p) => p.role == LobbyRole.listener).toList();
    final readySingers = singers.where((p) => p.isReady).length;
    final myId = me?.id ?? 'me';

    final (status, subStatus) = switch (widget.userRole) {
      LobbyRole.admin => (
        '$readySingers/${singers.length} singers ready',
        '${listeners.length} ${listeners.length == 1 ? 'listener' : 'listeners'} watching',
      ),
      LobbyRole.singer => (
        'Waiting for admin to start...',
        '$readySingers/${singers.length} singers ready',
      ),
      LobbyRole.listener => (
        'Watching mode',
        '${singers.length} ${singers.length == 1 ? 'singer' : 'singers'} preparing',
      ),
    };

    return Scaffold(
      body: Stack(
        children: [
          ChummeAmbientBackground(
            child: SafeArea(
              child: Column(
                children: [
                  _Header(
                    role: widget.userRole,
                    memberCount: participants.length,
                    onBack: () => context.pop(),
                    onMembers: () => setState(() => _membersOpen = true),
                  ),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: ChummeSpace.s6,
                          vertical: ChummeSpace.s5,
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 320),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _SpinningCover(imageUrl: widget.coverArt, title: widget.songTitle),
                              const SizedBox(height: ChummeSpace.s7),
                              Text(
                                widget.songTitle,
                                textAlign: TextAlign.center,
                                style: t.headlineMedium?.copyWith(fontSize: ChummeType.title),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: t.bodyLarge?.copyWith(
                                  color: c.textPrimary.withValues(alpha: 0.5),
                                  fontSize: ChummeType.subtitle,
                                ),
                              ),
                              const SizedBox(height: ChummeSpace.s7),
                              Text(status, style: t.bodyMedium?.copyWith(color: c.textSecondary)),
                              const SizedBox(height: 4),
                              Text(
                                subStatus,
                                style: t.bodySmall?.copyWith(
                                  color: c.textSecondary,
                                  fontSize: ChummeType.bodySm,
                                ),
                              ),
                              const SizedBox(height: ChummeSpace.s7),
                              switch (widget.userRole) {
                                LobbyRole.admin => _AdminControls(
                                  countdown: _countdown,
                                  onStart: _startCountdown,
                                ),
                                LobbyRole.singer => _SingerControls(
                                  ready: _ready,
                                  muted: _muted.contains(myId),
                                  onToggleReady: () => setState(() => _ready = !_ready),
                                  onToggleMute: () => setState(() => _toggle(_muted, myId)),
                                ),
                                LobbyRole.listener => const _ListenerControls(),
                              },
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _MembersPanel(
            open: _membersOpen,
            participants: participants,
            myId: myId,
            viewerRole: widget.userRole,
            onClose: () => setState(() => _membersOpen = false),
            onToggleMute: (id) => setState(() => _toggle(_muted, id)),
            onKick: (id) => setState(() => _removed.add(id)),
          ),
        ],
      ),
    );
  }

  void _toggle(Set<String> set, String id) => set.contains(id) ? set.remove(id) : set.add(id);
}

class _Header extends StatelessWidget {
  const _Header({
    required this.role,
    required this.memberCount,
    required this.onBack,
    required this.onMembers,
  });

  final LobbyRole role;
  final int memberCount;
  final VoidCallback onBack;
  final VoidCallback onMembers;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final admin = role == LobbyRole.admin;

    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s5),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.hairlineFaint)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          ChummeIconButton(
            size: 36,
            semanticLabel: 'Go back',
            onPressed: onBack,
            icon: const Icon(PhosphorIconsBold.arrowLeft),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: admin ? chumme.fills.brandBtn : c.textPrimary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(ChummeRadius.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Icon(role.icon, size: 14, color: c.textPrimary),
                Text(role.label, style: t.labelMedium?.copyWith(fontSize: ChummeType.bodySm)),
              ],
            ),
          ),
          Stack(
            clipBehavior: Clip.none,
            children: [
              ChummeIconButton(
                size: 36,
                semanticLabel: 'Members, $memberCount in room',
                onPressed: onMembers,
                icon: const Icon(PhosphorIconsBold.users),
              ),
              Positioned(
                top: -4,
                right: -4,
                child: ExcludeSemantics(
                  child: Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: chumme.fills.brandBtn, shape: BoxShape.circle),
                    child: Text(
                      '$memberCount',
                      style: t.labelSmall?.copyWith(fontSize: ChummeType.caption, letterSpacing: 0),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The cover, in a ring that turns. Still under reduced motion. RN `AlbumArt`.
class _SpinningCover extends StatefulWidget {
  const _SpinningCover({required this.imageUrl, required this.title});

  final String imageUrl;
  final String title;

  @override
  State<_SpinningCover> createState() => _SpinningCoverState();
}

class _SpinningCoverState extends State<_SpinningCover> with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(vsync: this, duration: const Duration(seconds: 8));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    const size = 224.0;
    const ring = 4.0;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size + ring * 2,
        child: Stack(
          alignment: Alignment.center,
          children: [
            RotationTransition(
              turns: _spin,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(
                    colors: [
                      ChummePalette.pink800,
                      c.pink500,
                      c.pink300,
                      c.pink500,
                      ChummePalette.pink800,
                    ],
                  ),
                ),
              ),
            ),
            ClipOval(
              child: Artwork(
                imageUrl: widget.imageUrl.isEmpty ? null : widget.imageUrl,
                size: size,
                radius: 0,
                fallbackKey: widget.title,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminControls extends StatelessWidget {
  const _AdminControls({required this.countdown, required this.onStart});

  final int? countdown;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: 'Start the session',
      excludeSemantics: true,
      child: Material(
        color: chumme.fills.brandBtn,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: countdown == null ? onStart : null,
          child: SizedBox(
            height: 64,
            width: double.infinity,
            child: Center(
              child: countdown != null
                  ? Text(
                      countdown == 0 ? '🎵' : '$countdown',
                      style: t.displayMedium?.copyWith(
                        fontSize: ChummeType.displayLg,
                        color: c.textPrimary,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 12,
                      children: [
                        Icon(PhosphorIconsFill.play, size: 24, color: c.textPrimary),
                        Text('Start Session', style: t.titleSmall?.copyWith(color: c.textPrimary)),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return Container(
      padding: const EdgeInsets.all(ChummeSpace.s4),
      decoration: BoxDecoration(
        color: c.textPrimary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.hairlineLight),
      ),
      child: child,
    );
  }
}

class _SingerControls extends StatelessWidget {
  const _SingerControls({
    required this.ready,
    required this.muted,
    required this.onToggleReady,
    required this.onToggleMute,
  });

  final bool ready;
  final bool muted;
  final VoidCallback onToggleReady;
  final VoidCallback onToggleMute;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    return Column(
      spacing: 12,
      children: [
        Semantics(
          button: true,
          selected: ready,
          label: ready ? 'Ready to sing. Tap to cancel' : 'Tap when ready to sing',
          excludeSemantics: true,
          child: Material(
            color: ready ? chumme.fills.brandBtn : c.textPrimary.withValues(alpha: 0.05),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: ready
                  ? BorderSide.none
                  : BorderSide(color: c.textPrimary.withValues(alpha: 0.2), width: 2),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onToggleReady,
              child: SizedBox(
                height: 64,
                width: double.infinity,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 12,
                  children: [
                    Icon(
                      ready ? PhosphorIconsBold.check : PhosphorIconsBold.x,
                      size: 24,
                      color: c.textPrimary,
                    ),
                    Text(ready ? 'Ready to Sing!' : 'Tap when Ready', style: t.titleSmall),
                  ],
                ),
              ),
            ),
          ),
        ),
        _Panel(
          child: Row(
            spacing: 12,
            children: [
              Icon(PhosphorIconsFill.microphone, size: 20, color: c.pink300),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Microphone', style: t.labelLarge?.copyWith(fontSize: ChummeType.body)),
                    Text(
                      muted ? 'Muted' : 'Ready to record',
                      style: t.bodySmall?.copyWith(
                        color: c.textSecondary,
                        fontSize: ChummeType.bodySm,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton.filled(
                tooltip: muted ? 'Unmute microphone' : 'Mute microphone',
                isSelected: muted,
                onPressed: onToggleMute,
                style: IconButton.styleFrom(
                  fixedSize: const Size.square(40),
                  backgroundColor: muted
                      ? ChummePalette.red450.withValues(alpha: 0.2)
                      : ChummePalette.pinkLegacyDark.withValues(alpha: 0.2),
                ),
                icon: Icon(
                  muted ? PhosphorIconsFill.microphoneSlash : PhosphorIconsFill.microphone,
                  size: 20,
                  color: muted ? ChummePalette.coral400 : c.pink300,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ListenerControls extends StatelessWidget {
  const _ListenerControls();

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    return Column(
      spacing: 12,
      children: [
        Container(
          width: double.infinity,
          height: 64,
          decoration: BoxDecoration(
            color: c.textPrimary.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.hairlineLight),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 12,
            children: [
              _Pulse(child: Icon(PhosphorIconsFill.eye, size: 24, color: chumme.fills.brandBtn)),
              Text('Watching Session', style: t.titleSmall?.copyWith(color: c.textSecondary)),
            ],
          ),
        ),
        _Panel(
          child: Row(
            spacing: 12,
            children: [
              Icon(PhosphorIconsFill.speakerHigh, size: 20, color: c.pink300),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text('Volume', style: t.labelLarge?.copyWith(fontSize: ChummeType.body)),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: 0.75,
                        minHeight: 6,
                        color: chumme.fills.brandBtn,
                        backgroundColor: c.textPrimary.withValues(alpha: 0.1),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _Panel(
          child: SizedBox(
            width: double.infinity,
            child: Text(
              'You’re in listener mode. Enjoy the performance!',
              textAlign: TextAlign.center,
              style: t.bodySmall?.copyWith(
                color: c.textPrimary.withValues(alpha: 0.5),
                fontSize: ChummeType.bodySm,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Swells and settles, forever. Still under reduced motion.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});

  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(seconds: 2));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: Tween(begin: 1.0, end: 1.2).animate(_controller), child: widget.child);
}

/// The members list, sliding in from the right over a dimmed lobby. Admins can
/// mute or remove others. RN `ParticipantsSidebar`.
class _MembersPanel extends StatelessWidget {
  const _MembersPanel({
    required this.open,
    required this.participants,
    required this.myId,
    required this.viewerRole,
    required this.onClose,
    required this.onToggleMute,
    required this.onKick,
  });

  final bool open;
  final List<_Participant> participants;
  final String myId;
  final LobbyRole viewerRole;
  final VoidCallback onClose;
  final ValueChanged<String> onToggleMute;
  final ValueChanged<String> onKick;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final duration = reduce ? Duration.zero : const Duration(milliseconds: 250);
    final singers = participants.where((p) => p.role != LobbyRole.listener).toList();
    final listeners = participants.where((p) => p.role == LobbyRole.listener).toList();

    return IgnorePointer(
      ignoring: !open,
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedOpacity(
              opacity: open ? 1 : 0,
              duration: duration,
              child: Semantics(
                button: true,
                label: 'Close members list',
                child: GestureDetector(
                  onTap: onClose,
                  child: ColoredBox(color: ChummePalette.black.withValues(alpha: 0.6)),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            bottom: 0,
            width: 280,
            child: AnimatedSlide(
              offset: open ? Offset.zero : const Offset(1, 0),
              duration: duration,
              curve: Curves.easeOutCubic,
              child: Material(
                color: c.bgApp,
                shape: Border(left: BorderSide(color: c.hairlineLight)),
                child: SafeArea(
                  child: Column(
                    children: [
                      Container(
                        height: 56,
                        padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s5),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: c.hairlineLight)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text('Members (${participants.length})', style: t.titleSmall),
                            ),
                            IconButton.filled(
                              tooltip: 'Close members list',
                              onPressed: onClose,
                              iconSize: 16,
                              style: IconButton.styleFrom(
                                fixedSize: const Size.square(32),
                                backgroundColor: c.textPrimary.withValues(alpha: 0.05),
                              ),
                              icon: const Icon(PhosphorIconsBold.x),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.all(ChummeSpace.s4),
                          children: [
                            _SectionLabel('SINGERS (${singers.length})'),
                            for (final p in singers)
                              _MemberRow(
                                p,
                                myId: myId,
                                viewer: viewerRole,
                                onMute: onToggleMute,
                                onKick: onKick,
                              ),
                            if (listeners.isNotEmpty) ...[
                              const SizedBox(height: ChummeSpace.s4),
                              _SectionLabel('LISTENERS (${listeners.length})'),
                              for (final p in listeners)
                                _MemberRow(
                                  p,
                                  myId: myId,
                                  viewer: viewerRole,
                                  onMute: onToggleMute,
                                  onKick: onKick,
                                ),
                            ],
                          ],
                        ),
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: ChummeSpace.s2),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: context.chumme.colors.textSecondary, letterSpacing: 0.5),
    ),
  );
}

class _MemberRow extends StatelessWidget {
  const _MemberRow(
    this.p, {
    required this.myId,
    required this.viewer,
    required this.onMute,
    required this.onKick,
  });

  final _Participant p;
  final String myId;
  final LobbyRole viewer;
  final ValueChanged<String> onMute;
  final ValueChanged<String> onKick;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final isSinger = p.role != LobbyRole.listener;
    final canModerate = viewer == LobbyRole.admin && p.id != myId;

    Widget control({
      required Widget icon,
      required String label,
      required Color color,
      required VoidCallback? onTap,
    }) => Semantics(
      button: onTap != null,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: color,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(dimension: 32, child: Center(child: icon)),
        ),
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: ChummeSpace.s2),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.textPrimary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.hairlineLight),
      ),
      child: Row(
        spacing: 12,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              ChummeAvatar(src: p.avatarUrl, name: p.name, size: 40),
              if (p.role == LobbyRole.admin)
                Positioned(
                  top: -4,
                  right: -4,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(color: chumme.fills.brandBtn, shape: BoxShape.circle),
                    child: Icon(PhosphorIconsFill.crown, size: 12, color: c.textPrimary),
                  ),
                ),
              if (isSinger && p.isReady)
                Positioned(
                  bottom: -4,
                  right: -4,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(
                      color: ChummePalette.mint400,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(PhosphorIconsBold.check, size: 12, color: c.textPrimary),
                  ),
                ),
            ],
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.labelLarge?.copyWith(fontSize: ChummeType.body),
                ),
                Text(
                  isSinger ? (p.isReady ? 'Ready' : 'Not ready') : 'Listening',
                  style: t.bodySmall?.copyWith(color: c.textSecondary, fontSize: ChummeType.bodySm),
                ),
              ],
            ),
          ),
          if (canModerate) ...[
            control(
              icon: Icon(
                p.isMuted ? PhosphorIconsRegular.microphoneSlash : PhosphorIconsRegular.microphone,
                size: 16,
                color: p.isMuted ? ChummePalette.coral400 : c.textPrimary,
              ),
              label: '${p.isMuted ? 'Unmute' : 'Mute'} ${p.name}',
              color: p.isMuted
                  ? ChummePalette.red450.withValues(alpha: 0.2)
                  : c.textPrimary.withValues(alpha: 0.1),
              onTap: () => onMute(p.id),
            ),
            const SizedBox(width: 4),
            control(
              icon: Icon(PhosphorIconsRegular.userMinus, size: 16, color: c.textPrimary),
              label: 'Remove ${p.name} from the room',
              color: ChummePalette.red450.withValues(alpha: 0.2),
              onTap: () => onKick(p.id),
            ),
          ] else
            control(
              icon: Icon(
                PhosphorIconsRegular.microphone,
                size: 16,
                color: p.isMuted ? ChummePalette.coral400 : c.textPrimary.withValues(alpha: 0.4),
              ),
              label: p.isMuted ? '${p.name} is muted' : '${p.name}’s microphone',
              color: c.textPrimary.withValues(alpha: 0.1),
              onTap: null,
            ),
        ],
      ),
    );
  }
}
