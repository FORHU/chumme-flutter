import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../community/widgets/community_state_view.dart';
import '../data/studio_repository.dart';
import '../providers/studio_providers.dart';
import '../widgets/collab_loading_splash.dart';
import '../widgets/create_room_form.dart';

enum _Tab { rooms, create }

/// Where "Find a room" lands: the open Crowdsinging rooms, and a tab to start
/// one. Port of RN `app/(tabs)/collaboration/room-browser.tsx` +
/// `RoomBrowserScreen`.
///
/// A new room goes to the room overview, where the host picks the song, as in
/// RN. Rooms with no song yet are hidden from everyone but their host, so
/// nobody lands in one that can't start.
///
/// Tapping a room joins it (`POST /:id/join`, with the code for a private one,
/// asked for first) and opens the karaoke screen, where the room's song is
/// waiting. The "one moment" cover shows until it opens.
class RoomBrowserScreen extends ConsumerStatefulWidget {
  const RoomBrowserScreen({super.key});

  @override
  ConsumerState<RoomBrowserScreen> createState() => _RoomBrowserScreenState();
}

class _RoomBrowserScreenState extends ConsumerState<RoomBrowserScreen> {
  static const _codeAlphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

  _Tab _tab = _Tab.rooms;
  String? _deletingId;
  bool _creating = false;
  bool _joining = false;
  void Function()? _stopListening;

  @override
  void initState() {
    super.initState();
    // A room closing anywhere drops off the list straight away.
    unawaited(
      ref
          .read(studioSocketProvider)
          .onClosed(() {
            if (mounted) ref.invalidate(studiosProvider);
          })
          .then<void>(
            (stop) {
              if (mounted) {
                _stopListening = stop;
              } else {
                stop();
              }
            },
            onError: (Object e) => Log.warn('[RoomBrowser] Could not listen for closed rooms: $e'),
          ),
    );
  }

  @override
  void dispose() {
    _stopListening?.call();
    super.dispose();
  }

  void _toast(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  String _errorText(Object e, String fallback) => e is ApiException ? e.message : fallback;

  /// Six characters, like the code the join dialog asks for.
  String _newCode() {
    final random = math.Random.secure();
    return List.generate(6, (_) => _codeAlphabet[random.nextInt(_codeAlphabet.length)]).join();
  }

  Future<void> _create(String name, {required bool isPrivate}) async {
    setState(() => _creating = true);
    try {
      final code = isPrivate ? _newCode() : null;
      final studio = await ref.read(studioRepositoryProvider).create(name: name, keyPassword: code);
      unawaited(HapticFeedback.mediumImpact());
      if (!mounted) return;
      // Not awaited: the splash comes down as the overview slides in.
      unawaited(
        context
            .push<void>(
              Routes.collabRoomOverviewLocation(
                roomId: studio.id,
                inviteCode: studio.keyPassword ?? code ?? '',
              ),
            )
            .then((_) {
              if (mounted) ref.invalidate(studiosProvider);
            }),
      );
    } on Object catch (e) {
      Log.warn('[RoomBrowser] Failed to create studio: $e');
      if (mounted) _toast(_errorText(e, 'Failed to create room'));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _open(Studio studio, {required bool isOwner}) async {
    unawaited(HapticFeedback.mediumImpact());
    if (studio.isPrivate && !isOwner) {
      // Guests need the code.
      final code = await showDialog<String>(
        context: context,
        builder: (_) => const _RoomCodeDialog(),
      );
      if (code == null || !mounted) return;
      return _join(studio, code);
    }
    // Public rooms, or the host of a private one: straight in.
    return _join(studio, isOwner && studio.isPrivate ? studio.keyPassword : null);
  }

  /// Joins [studio] and opens the karaoke screen. [keyPassword] is the room's
  /// code, for a private one.
  Future<void> _join(Studio studio, String? keyPassword) async {
    if (_joining) return;
    setState(() => _joining = true);
    try {
      await ref.read(studioRepositoryProvider).join(studio.id, keyPassword: keyPassword);
      if (!mounted) return;
      await context.push<void>(
        Routes.lyricsRecordingLocation(studioId: studio.id, keyPassword: keyPassword),
      );
      // A room may have closed while we were in it.
      if (mounted) ref.invalidate(studiosProvider);
    } on Object catch (e) {
      Log.warn('[RoomBrowser] Failed to join room: $e');
      if (mounted) _toast(_errorText(e, 'Failed to join room. Please try again.'));
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _delete(Studio studio) async {
    unawaited(HapticFeedback.mediumImpact());
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Room'),
        content: Text(
          'Are you sure you want to delete "${studio.name}"? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete', style: TextStyle(color: ChummePalette.coral400)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _deletingId = studio.id);
    try {
      await ref.read(studioRepositoryProvider).close(studio.id);
      if (mounted) ref.invalidate(studiosProvider);
    } on Object catch (e) {
      if (mounted) _toast(_errorText(e, 'Failed to delete room'));
    } finally {
      if (mounted) setState(() => _deletingId = null);
    }
  }

  Future<void> _refresh() =>
      ref.refresh(studiosProvider.future).then<void>((_) {}, onError: (_) {});

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          ChummeAmbientBackground(
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      ChummeSpace.s4,
                      ChummeSpace.s4,
                      ChummeSpace.s4,
                      ChummeSpace.s6,
                    ),
                    child: Row(
                      children: [
                        ChummeIconButton(
                          size: 36,
                          semanticLabel: 'Go back',
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            context.pop();
                          },
                          icon: const Icon(PhosphorIconsBold.arrowLeft),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  'Crowdsinging',
                                  style: t.titleLarge?.copyWith(fontSize: 20, letterSpacing: -0.3),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Join or create a room',
                                style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        // Keeps the title centred.
                        const SizedBox(width: 36),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      ChummeSpace.s4,
                      0,
                      ChummeSpace.s4,
                      ChummeSpace.s5,
                    ),
                    child: _Tabs(
                      selected: _tab,
                      onSelected: (tab) {
                        HapticFeedback.lightImpact();
                        setState(() => _tab = tab);
                      },
                    ),
                  ),
                  Expanded(
                    child: switch (_tab) {
                      _Tab.create => ListView(
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(
                          ChummeSpace.s4,
                          0,
                          ChummeSpace.s4,
                          ChummeSpace.s7,
                        ),
                        children: [CreateRoomForm(onCreate: _create)],
                      ),
                      _Tab.rooms => _Rooms(
                        currentUserId: ref.watch(currentUserProvider)?.id,
                        deletingId: _deletingId,
                        onRefresh: _refresh,
                        onOpen: _open,
                        onDelete: _delete,
                      ),
                    },
                  ),
                ],
              ),
            ),
          ),
          if (_creating || _joining) const Positioned.fill(child: CollabLoadingSplash()),
        ],
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.selected, required this.onSelected});

  final _Tab selected;
  final ValueChanged<_Tab> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    Widget tab(_Tab value, IconData icon, String label, String semanticLabel) {
      final active = selected == value;
      final tone = active ? c.brandPrimary : ChummePalette.white.withValues(alpha: 0.5);
      return Expanded(
        child: Semantics(
          button: true,
          selected: active,
          label: semanticLabel,
          excludeSemantics: true,
          onTap: () => onSelected(value),
          child: Material(
            color: active ? ChummePalette.pinkLegacy.withValues(alpha: 0.15) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onSelected(value),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: ChummeSpace.s2,
                  children: [
                    Icon(icon, size: 18, color: tone),
                    Text(
                      label,
                      style: t.labelMedium?.copyWith(color: active ? c.brandPrimary : c.textMuted),
                    ),
                  ],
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
        color: ChummePalette.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ChummePalette.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        children: [
          tab(_Tab.rooms, PhosphorIconsBold.globe, 'Rooms', 'Rooms'),
          tab(_Tab.create, PhosphorIconsBold.plusCircle, 'Create Room', 'Create a room'),
        ],
      ),
    );
  }
}

/// The "Rooms" tab. Only rooms whose host has picked a song are listed: one
/// without is still being set up (or was abandoned), and joining it ends on a
/// "Room Not Active" dead end. Hosts still see their own, to resume or delete.
class _Rooms extends ConsumerWidget {
  const _Rooms({
    required this.currentUserId,
    required this.deletingId,
    required this.onRefresh,
    required this.onOpen,
    required this.onDelete,
  });

  final String? currentUserId;
  final String? deletingId;
  final Future<void> Function() onRefresh;
  final Future<void> Function(Studio studio, {required bool isOwner}) onOpen;
  final Future<void> Function(Studio studio) onDelete;

  bool _visible(Studio s) =>
      !s.deleted && (s.hasSong || (currentUserId != null && s.ownerId == currentUserId));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final studios = ref.watch(studiosProvider);

    /// Something scrollable for the pull to refresh to grab.
    Widget message(Widget child) => ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: ChummeSpace.s4),
      children: [child],
    );

    return RefreshIndicator(
      color: c.brandPrimary,
      onRefresh: onRefresh,
      child: studios.when(
        skipLoadingOnReload: true,
        loading: () => message(
          Column(
            spacing: ChummeSpace.s2,
            children: [
              const CircularProgressIndicator(),
              Padding(
                padding: const EdgeInsets.only(top: ChummeSpace.s2),
                child: Text('Loading rooms...', style: t.bodyMedium?.copyWith(color: c.textMuted)),
              ),
            ],
          ),
        ),
        error: (e, _) => message(
          SizedBox(
            height: 320,
            child: CommunityStateView(
              icon: PhosphorIconsFill.warningCircle,
              title: 'Something went wrong',
              subtitle: e is ApiException ? e.message : 'Failed to load rooms. Please try again.',
              onRetry: () => ref.invalidate(studiosProvider),
            ),
          ),
        ),
        data: (all) {
          final shown = all.where(_visible).toList();
          if (shown.isEmpty) {
            return message(
              Column(
                children: [
                  Icon(
                    PhosphorIconsBold.musicNotes,
                    size: 48,
                    color: ChummePalette.white.withValues(alpha: 0.3),
                  ),
                  const SizedBox(height: ChummeSpace.s4),
                  Text('No active rooms', style: t.titleMedium?.copyWith(color: c.textMuted)),
                  const SizedBox(height: ChummeSpace.s2),
                  Text(
                    'Be the first to create one!',
                    style: t.bodyMedium?.copyWith(color: c.textMuted),
                  ),
                ],
              ),
            );
          }
          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(ChummeSpace.s4, 0, ChummeSpace.s4, ChummeSpace.s7),
            itemCount: shown.length,
            separatorBuilder: (_, _) => const SizedBox(height: ChummeSpace.s4),
            itemBuilder: (context, i) {
              final studio = shown[i];
              final isOwner = currentUserId != null && studio.ownerId == currentUserId;
              return _Entrance(
                key: ValueKey(studio.id),
                index: i,
                child: _RoomCard(
                  studio: studio,
                  isOwner: isOwner,
                  deleting: deletingId == studio.id,
                  onTap: () => onOpen(studio, isOwner: isOwner),
                  onDelete: () => onDelete(studio),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Fades a card up into place, the first few staggered. RN `FadeInDown` with a
/// delay of `200 + min(index, 5) * 100` ms; later cards (mounted while
/// scrolling) all enter together, so they don't lag.
class _Entrance extends StatefulWidget {
  const _Entrance({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  static const _maxStaggered = 5;

  @override
  State<_Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<_Entrance> with SingleTickerProviderStateMixin {
  static const _slide = Duration(milliseconds: 450);

  late final int _delayMs = 200 + math.min(widget.index, _Entrance._maxStaggered) * 100;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _delayMs) + _slide,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Interval(_delayMs / (_delayMs + _slide.inMilliseconds), 1, curve: Curves.easeOutCubic),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    MediaQuery.disableAnimationsOf(context) ? _controller.value = 1 : _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _curve,
    child: widget.child,
    builder: (context, child) => Opacity(
      opacity: _curve.value,
      child: Transform.translate(offset: Offset(0, -20 * (1 - _curve.value)), child: child),
    ),
  );
}

class _RoomCard extends StatelessWidget {
  const _RoomCard({
    required this.studio,
    required this.isOwner,
    required this.deleting,
    required this.onTap,
    required this.onDelete,
  });

  final Studio studio;
  final bool isOwner;
  final bool deleting;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final fill = chumme.fills.brandBtn;
    final isPrivate = studio.isPrivate;
    final isLive = studio.activeMembers > 0;

    Widget badge({required Color background, required Widget child}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(8)),
      child: child,
    );

    TextStyle? badgeText(Color color) =>
        t.labelSmall?.copyWith(color: color, fontSize: 10, letterSpacing: 0.5);

    final tint = isPrivate ? c.pink500 : fill;

    // The delete button is a sibling of the card, not inside it: the card's
    // semantics swallow everything under them, and delete must stay its own
    // control.
    return Stack(
      children: [
        Semantics(
          button: true,
          label: '${isPrivate ? 'Private' : 'Public'} room: ${studio.name}',
          hint: isPrivate && !isOwner
              ? 'Asks for the invite code before joining'
              : 'Joins this room',
          excludeSemantics: true,
          child: Material(
            color: tint.withValues(alpha: 0.1),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: tint.withValues(alpha: isPrivate ? 0.18 : 0.2)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(ChummeSpace.s4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      // The badge row is as tall as the delete button beside it.
                      constraints: BoxConstraints(minHeight: isOwner ? 32 : 0),
                      child: Padding(
                        padding: EdgeInsets.only(right: isOwner ? 40 : 0),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: ChummeSpace.s2,
                            runSpacing: ChummeSpace.s2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (isLive)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: ChummePalette.red450.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    spacing: 4,
                                    children: [
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: const BoxDecoration(
                                          color: ChummePalette.coral400,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      Text('LIVE', style: badgeText(ChummePalette.coral400)),
                                    ],
                                  ),
                                ),
                              if (studio.studioType != null)
                                badge(
                                  background: fill.withValues(alpha: 0.2),
                                  child: Text('Crowd', style: badgeText(c.brandPrimary)),
                                ),
                              badge(
                                background: isPrivate
                                    ? c.pink500.withValues(alpha: 0.18)
                                    : fill.withValues(alpha: 0.2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: 4,
                                  children: [
                                    Icon(
                                      isPrivate ? PhosphorIconsBold.lock : PhosphorIconsBold.globe,
                                      size: 10,
                                      color: isPrivate ? c.brandPrimary : c.brandPrimaryPressed,
                                    ),
                                    Text(
                                      isPrivate ? 'Private' : 'Public',
                                      style: badgeText(c.brandPrimary),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: ChummeSpace.s3),
                    Text(studio.name, style: t.titleMedium?.copyWith(fontSize: 17)),
                    const SizedBox(height: 3),
                    Text(
                      'by ${studio.ownerName ?? 'Unknown'}',
                      style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 12),
                    ),
                    const SizedBox(height: ChummeSpace.s4),
                    Row(
                      spacing: 6,
                      children: [
                        Icon(
                          PhosphorIconsFill.users,
                          size: 14,
                          color: ChummePalette.white.withValues(alpha: 0.6),
                        ),
                        Text(
                          '${studio.activeMembers} active'
                          '${studio.totalMembers > 0 ? ' / ${studio.totalMembers} members' : ''}',
                          style: t.labelMedium?.copyWith(color: c.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: ChummeSpace.s4),
                    // One treatment for both: the lock and "Enter Code" already say
                    // private, so a second pink would be redundant.
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: ChummeSpace.s2,
                        children: [
                          Icon(
                            isPrivate ? PhosphorIconsFill.lock : PhosphorIconsFill.musicNotes,
                            size: 16,
                            color: c.textOnBrand,
                          ),
                          Text(
                            isPrivate ? 'Enter Code to Join' : 'Join Room',
                            style: t.labelLarge?.copyWith(color: c.textOnBrand),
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
        if (isOwner)
          Positioned(
            top: ChummeSpace.s4,
            right: ChummeSpace.s4,
            child: Semantics(
              button: true,
              enabled: !deleting,
              label: 'Delete room ${studio.name}',
              excludeSemantics: true,
              onTap: deleting ? null : onDelete,
              child: Material(
                color: ChummePalette.red450.withValues(alpha: 0.15),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: deleting ? null : onDelete,
                  child: SizedBox.square(
                    dimension: 32,
                    child: Center(
                      child: deleting
                          ? const SizedBox.square(
                              dimension: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ChummePalette.coral400,
                              ),
                            )
                          : const Icon(
                              PhosphorIconsBold.trash,
                              size: 16,
                              color: ChummePalette.coral400,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Asks a guest for a private room's code: six letters or numbers.
class _RoomCodeDialog extends StatefulWidget {
  const _RoomCodeDialog();

  @override
  State<_RoomCodeDialog> createState() => _RoomCodeDialogState();
}

class _RoomCodeDialogState extends State<_RoomCodeDialog> {
  static const _length = 6;

  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  bool get _complete => _code.text.length == _length;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final fill = chumme.fills.brandBtn;

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.pink500.withValues(alpha: 0.18)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(ChummeSpace.s6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
              child: Icon(PhosphorIconsFill.lock, size: 24, color: c.textOnBrand),
            ),
            const SizedBox(height: ChummeSpace.s4),
            Text('Enter Room Code', style: t.titleLarge?.copyWith(fontSize: 20)),
            const SizedBox(height: ChummeSpace.s2),
            Text(
              'This room is private. Enter the invite code to join.',
              textAlign: TextAlign.center,
              style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 13),
            ),
            const SizedBox(height: ChummeSpace.s5),
            Semantics(
              textField: true,
              label: 'Room code',
              hint: 'Six letters or numbers',
              child: TextField(
                controller: _code,
                autofocus: true,
                textAlign: TextAlign.center,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                style: t.titleMedium?.copyWith(letterSpacing: 2),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                  TextInputFormatter.withFunction(
                    (old, value) => value.copyWith(text: value.text.toUpperCase()),
                  ),
                  LengthLimitingTextInputFormatter(_length),
                ],
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _complete ? Navigator.of(context).pop(_code.text) : null,
                decoration: const InputDecoration(hintText: 'ABC123', counterText: ''),
              ),
            ),
            const SizedBox(height: ChummeSpace.s5),
            Row(
              spacing: ChummeSpace.s3,
              children: [
                Expanded(
                  child: SizedBox(
                    width: double.infinity,
                    child: ChummeButton(
                      label: 'Cancel',
                      variant: ChummeButtonVariant.secondary,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
                Expanded(
                  child: SizedBox(
                    width: double.infinity,
                    child: ChummeButton(
                      label: 'Join',
                      semanticLabel: 'Join room',
                      onPressed: _complete ? () => Navigator.of(context).pop(_code.text) : null,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
