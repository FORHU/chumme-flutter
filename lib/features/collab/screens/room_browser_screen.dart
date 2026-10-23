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
import '../data/music_models.dart';
import '../data/studio_repository.dart';
import '../providers/library_providers.dart';
import '../providers/studio_providers.dart';
import '../widgets/artwork.dart';
import '../widgets/collab_loading_splash.dart';
import '../widgets/create_room_form.dart';
import '../widgets/options_sheet.dart';
import '../widgets/room_section_label.dart';

enum _Tab { rooms, create }

/// Where "Find a room" lands: the open Crowdsinging rooms, and a tab to start
/// one. Port of RN `app/(tabs)/collaboration/room-browser.tsx` +
/// `RoomBrowserScreen`.
///
/// Each room is listed by the song it's singing, so a guest can pick one by
/// its song. Rooms with no song yet are hidden from everyone but their host,
/// so nobody lands in one that can't start. Your own room is marked, offers
/// Resume, and keeps Delete in its ⋯ menu.
///
/// A new room is made with its songs already picked (Start a room) and goes to
/// the room-ready screen, where the host shares the invite and starts.
///
/// Tapping a room joins it (`POST /:id/join`) and opens the karaoke screen,
/// where the room's song is waiting. A private room asks a guest for its code
/// in a sheet that stays open on a wrong code and says so beside the field.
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

  void _selectTab(_Tab tab) {
    HapticFeedback.lightImpact();
    setState(() => _tab = tab);
  }

  /// Six characters, like the code the join sheet asks for.
  String _newCode() {
    final random = math.Random.secure();
    return List.generate(6, (_) => _codeAlphabet[random.nextInt(_codeAlphabet.length)]).join();
  }

  Future<void> _create(String name, {required bool isPrivate, required List<Track> songs}) async {
    setState(() => _creating = true);
    try {
      final code = isPrivate ? _newCode() : null;
      final studio = await ref.read(studioRepositoryProvider).create(name: name, keyPassword: code);
      unawaited(HapticFeedback.mediumImpact());
      if (!mounted) return;
      // Not awaited: the splash comes down as the room-ready screen slides in.
      unawaited(
        context
            .push<void>(
              Routes.collabRoomOverviewLocation(
                roomId: studio.id,
                inviteCode: studio.keyPassword ?? code ?? '',
                roomName: studio.name.isNotEmpty ? studio.name : name,
              ),
              extra: songs,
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

  Future<void> _open(Studio studio, {required bool isOwner, Track? song}) async {
    unawaited(HapticFeedback.mediumImpact());
    if (studio.isPrivate && !isOwner) {
      // Guests need the code. The sheet joins with it, and closes only once
      // that works.
      final code = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        builder: (_) =>
            _RoomCodeSheet(studio: studio, song: song, join: (code) => _tryJoin(studio, code)),
      );
      if (code == null || !mounted) return;
      return _enter(studio, code);
    }
    // Public rooms, or the host of a private one: straight in.
    return _join(studio, isOwner && studio.isPrivate ? studio.keyPassword : null);
  }

  /// Joins [studio] with [code] for the code sheet: null once in, else what to
  /// say beside the field.
  Future<String?> _tryJoin(Studio studio, String code) async {
    try {
      await ref.read(studioRepositoryProvider).join(studio.id, keyPassword: code);
      return null;
    } on Object catch (e) {
      Log.warn('[RoomBrowser] Failed to join private room: $e');
      if (e is ApiException && const {400, 401, 403}.contains(e.statusCode)) {
        return "That code didn't match. Check it with the host.";
      }
      return _errorText(e, "Couldn't join the room. Please try again.");
    }
  }

  /// Joins [studio] and opens the karaoke screen. [keyPassword] is the room's
  /// code, for a private one.
  Future<void> _join(Studio studio, String? keyPassword) async {
    if (_joining) return;
    setState(() => _joining = true);
    try {
      await ref.read(studioRepositoryProvider).join(studio.id, keyPassword: keyPassword);
      if (!mounted) return;
      await _enter(studio, keyPassword);
    } on Object catch (e) {
      Log.warn('[RoomBrowser] Failed to join room: $e');
      if (mounted) _toast(_errorText(e, 'Failed to join room. Please try again.'));
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  /// Opens the karaoke screen for a room already joined.
  Future<void> _enter(Studio studio, String? keyPassword) async {
    await context.push<void>(
      Routes.lyricsRecordingLocation(studioId: studio.id, keyPassword: keyPassword),
    );
    // A room may have closed while we were in it.
    if (mounted) ref.invalidate(studiosProvider);
  }

  Future<void> _delete(Studio studio) async {
    unawaited(HapticFeedback.mediumImpact());
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this room?'),
        content: Text('"${studio.name}" closes for everyone in it. This can\'t be undone.'),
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

  void _roomOptions(Studio studio, Track? song) => showOptionsSheet(
    context,
    title: studio.name,
    subtitle: song == null ? null : _songLine(song),
    artworkUrl: song?.coverUrl,
    actions: [
      SheetAction(
        icon: PhosphorIconsRegular.trash,
        label: 'Delete room',
        destructive: true,
        onPressed: () => _delete(studio),
      ),
    ],
  );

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
                      ChummeSpace.s3,
                    ),
                    child: Row(
                      spacing: ChummeSpace.s2,
                      children: [
                        ChummeIconButton(
                          semanticLabel: 'Go back',
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            context.pop();
                          },
                          icon: const Icon(PhosphorIconsBold.caretLeft),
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
                              const SizedBox(height: 2),
                              Text(
                                'Join or start a room',
                                style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        // Keeps the title centred.
                        const SizedBox(width: 44),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      ChummeSpace.s4,
                      ChummeSpace.s1,
                      ChummeSpace.s4,
                      ChummeSpace.s5,
                    ),
                    child: _Tabs(selected: _tab, onSelected: _selectTab),
                  ),
                  Expanded(
                    child: switch (_tab) {
                      _Tab.create => CreateRoomForm(onCreate: _create),
                      _Tab.rooms => _Rooms(
                        currentUserId: ref.watch(currentUserProvider)?.id,
                        deletingId: _deletingId,
                        onRefresh: _refresh,
                        onOpen: _open,
                        onMore: _roomOptions,
                        onStart: () => _selectTab(_Tab.create),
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

/// "Song · Artist", or just the song.
String _songLine(Track song) =>
    song.artistLabel.isEmpty ? song.title : '${song.title} · ${song.artistLabel}';

/// Rooms / Start a room. The one segmented-control style for the whole flow.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.selected, required this.onSelected});

  final _Tab selected;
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
          label: label,
          excludeSemantics: true,
          onTap: () => onSelected(value),
          child: Material(
            color: active ? chumme.fills.brandBtn : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onSelected(value),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Center(
                  child: Text(
                    label,
                    style: t.labelLarge?.copyWith(
                      fontSize: 14,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      color: active ? c.textOnBrand : c.textSecondary,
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
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        spacing: 4,
        children: [tab(_Tab.rooms, 'Rooms'), tab(_Tab.create, 'Start a room')],
      ),
    );
  }
}

/// The "Rooms" tab. Only rooms whose host has picked a song are listed: one
/// without is still being set up (or was abandoned), and joining it ends on a
/// "Room Not Active" dead end. Hosts still see their own, to resume or delete.
///
/// Each room's song comes from the song list, by id; one not in it (the list
/// is capped) just goes without its song line.
class _Rooms extends ConsumerWidget {
  const _Rooms({
    required this.currentUserId,
    required this.deletingId,
    required this.onRefresh,
    required this.onOpen,
    required this.onMore,
    required this.onStart,
  });

  final String? currentUserId;
  final String? deletingId;
  final Future<void> Function() onRefresh;
  final Future<void> Function(Studio studio, {required bool isOwner, Track? song}) onOpen;
  final void Function(Studio studio, Track? song) onMore;
  final VoidCallback onStart;

  bool _visible(Studio s) =>
      !s.deleted && (s.hasSong || (currentUserId != null && s.ownerId == currentUserId));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final studios = ref.watch(studiosProvider);
    final songs = {for (final s in ref.watch(songListProvider).value ?? const <Track>[]) s.id: s};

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
            child: ChummeStateView(
              icon: PhosphorIconsFill.warningCircle,
              title: 'Something went wrong',
              subtitle: e is ApiException ? e.message : 'Failed to load rooms. Please try again.',
              onRetry: () => ref.invalidate(studiosProvider),
            ),
          ),
        ),
        data: (all) {
          final shown = all.where(_visible).toList();
          if (shown.isEmpty) return _EmptyRooms(onStart: onStart, onRefresh: onRefresh);
          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(ChummeSpace.s4, 0, ChummeSpace.s4, ChummeSpace.s7),
            itemCount: shown.length + 1,
            separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 0 : ChummeSpace.s2),
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: ChummeSpace.s2),
                  child: Row(
                    children: [
                      Expanded(child: RoomSectionLabel('LIVE NOW · ${shown.length}')),
                      Text(
                        'Pull to refresh',
                        style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                );
              }
              final studio = shown[i - 1];
              final isOwner = currentUserId != null && studio.ownerId == currentUserId;
              final song = studio.hasSong ? songs[studio.activeSongId] : null;
              return _Entrance(
                key: ValueKey(studio.id),
                index: i - 1,
                child: _RoomRow(
                  studio: studio,
                  song: song,
                  isOwner: isOwner,
                  deleting: deletingId == studio.id,
                  onTap: () => onOpen(studio, isOwner: isOwner, song: song),
                  onMore: () => onMore(studio, song),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// No rooms live: a real way forward, straight to the Start a room tab.
class _EmptyRooms extends StatelessWidget {
  const _EmptyRooms({required this.onStart, required this.onRefresh});

  final VoidCallback onStart;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return LayoutBuilder(
      // Fills the tab, so it centres, and still scrolls for pull to refresh.
      builder: (context, box) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, ChummeSpace.s6, 32, 96),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: c.brandPrimary.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(PhosphorIconsRegular.microphone, size: 40, color: c.brandPrimary),
                ),
                const SizedBox(height: ChummeSpace.s4),
                Text(
                  'No rooms live right now',
                  textAlign: TextAlign.center,
                  style: t.titleMedium?.copyWith(fontSize: 20),
                ),
                const SizedBox(height: ChummeSpace.s4),
                Text(
                  'Start one, pick a song and invite your friends. It takes a few seconds.',
                  textAlign: TextAlign.center,
                  style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 15, height: 1.5),
                ),
                const SizedBox(height: ChummeSpace.s6),
                ChummeButton(size: ChummeButtonSize.lg, label: 'Start a room', onPressed: onStart),
                const SizedBox(height: ChummeSpace.s2),
                TextButton(
                  onPressed: onRefresh,
                  style: TextButton.styleFrom(
                    foregroundColor: c.brandPrimary,
                    minimumSize: const Size(44, 44),
                  ),
                  child: const Text('Refresh'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades a row up into place, the first few staggered. RN `FadeInDown` with a
/// delay of `200 + min(index, 5) * 100` ms; later rows (mounted while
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

/// One room: its song's cover, name, song and who's in it. Your own is
/// tinted, says so, and has Resume and a ⋯ menu.
class _RoomRow extends StatelessWidget {
  const _RoomRow({
    required this.studio,
    required this.song,
    required this.isOwner,
    required this.deleting,
    required this.onTap,
    required this.onMore,
  });

  final Studio studio;
  final Track? song;
  final bool isOwner;
  final bool deleting;
  final VoidCallback onTap;
  final VoidCallback onMore;

  static const _moreSize = 44.0;

  @override
  Widget build(BuildContext context) {
    final chumme = context.chumme;
    final c = chumme.colors;
    final t = Theme.of(context).textTheme;
    final isPrivate = studio.isPrivate;
    final singing = studio.activeMembers;
    final song = this.song;

    final songText = song != null
        ? _songLine(song)
        : (studio.hasSong ? null : 'No song picked yet');
    final status = isOwner
        ? '$singing here'
        : [
            singing == 0 ? 'Nobody singing yet' : '$singing singing',
            if (isPrivate) 'code needed' else 'by ${studio.ownerName ?? 'Unknown'}',
          ].join(' · ');

    final card = Semantics(
      button: true,
      label: [
        if (isOwner) 'Your room',
        '${isPrivate ? 'Private' : 'Public'} room: ${studio.name}',
        ?songText,
        status,
      ].join('. '),
      hint: isOwner
          ? 'Resumes this room'
          : (isPrivate ? 'Asks for the room code before joining' : 'Joins this room'),
      excludeSemantics: true,
      child: Material(
        color: isOwner
            ? c.brandPrimary.withValues(alpha: 0.10)
            : c.textPrimary.withValues(alpha: 0.04),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isOwner
                ? c.brandPrimary.withValues(alpha: 0.30)
                : c.textPrimary.withValues(alpha: 0.06),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              spacing: 12,
              children: [
                Artwork(
                  imageUrl: song?.coverUrl,
                  size: 56,
                  radius: 12,
                  fallbackKey: song?.title ?? studio.name,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Row(
                        spacing: 6,
                        children: [
                          Flexible(
                            child: Text(
                              studio.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.titleSmall?.copyWith(fontSize: 15),
                            ),
                          ),
                          if (isPrivate)
                            Icon(PhosphorIconsBold.lock, size: 14, color: c.textSecondary),
                        ],
                      ),
                      if (songText != null)
                        Text(
                          songText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodySmall?.copyWith(color: c.textSecondary, fontSize: 13),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: isOwner
                            // Resume leaves this column narrow, so the head
                            // count drops below the badge rather than clip.
                            ? Wrap(
                                spacing: 8,
                                runSpacing: 2,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: c.brandPrimary.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(ChummeRadius.pill),
                                    ),
                                    child: Text(
                                      'Your room',
                                      style: t.labelSmall?.copyWith(
                                        color: c.brandPrimary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    status,
                                    style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 12),
                                  ),
                                ],
                              )
                            : Row(
                                spacing: 6,
                                children: [
                                  if (singing > 0)
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        color: ChummePalette.mint400,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  Flexible(
                                    child: Text(
                                      status,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.bodySmall?.copyWith(
                                        color: c.textMuted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
                if (isOwner) ...[
                  // Part of the card's tap; the label is all it adds.
                  Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s4),
                    alignment: Alignment.center,
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: chumme.fills.brandBtn,
                    ),
                    child: Text(
                      'Resume',
                      style: t.labelLarge?.copyWith(fontSize: 14, color: c.textOnBrand),
                    ),
                  ),
                  // Room for the ⋯ button laid over the card, past the
                  // card's padding and this row's gap.
                  const SizedBox(width: _moreSize - 20),
                ] else
                  Icon(PhosphorIconsBold.caretRight, size: 20, color: c.textMuted),
              ],
            ),
          ),
        ),
      ),
    );

    if (!isOwner) return card;

    // The ⋯ button is a sibling of the card, not inside it: the card's
    // semantics swallow everything under them, and it must stay its own
    // control.
    return Stack(
      children: [
        card,
        Positioned(
          right: 2,
          top: 0,
          bottom: 0,
          child: Center(
            child: deleting
                ? const SizedBox.square(
                    dimension: _moreSize,
                    child: Center(
                      child: SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                : IconButton(
                    tooltip: 'More options for ${studio.name}',
                    onPressed: onMore,
                    constraints: const BoxConstraints.tightFor(width: _moreSize, height: _moreSize),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      PhosphorIconsBold.dotsThreeVertical,
                      size: 20,
                      color: c.textSecondary,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// Asks a guest for a private room's code, six letters or numbers, and joins
/// with it. A wrong code keeps the sheet open and says why beside the field;
/// fixing the code clears it.
class _RoomCodeSheet extends StatefulWidget {
  const _RoomCodeSheet({required this.studio, required this.song, required this.join});

  final Studio studio;
  final Track? song;

  /// Null once joined, else the error to show.
  final Future<String?> Function(String code) join;

  @override
  State<_RoomCodeSheet> createState() => _RoomCodeSheetState();
}

class _RoomCodeSheetState extends State<_RoomCodeSheet> {
  static const _length = 6;

  final _code = TextEditingController();
  String? _error;
  bool _joining = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  bool get _complete => _code.text.length == _length;

  Future<void> _submit() async {
    if (!_complete || _joining) return;
    setState(() {
      _joining = true;
      _error = null;
    });
    final code = _code.text;
    final error = await widget.join(code);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(code);
      return;
    }
    unawaited(HapticFeedback.heavyImpact());
    setState(() {
      _joining = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final studio = widget.studio;
    final song = widget.song;
    final error = _error;
    final singing = studio.activeMembers;

    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color, width: width),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        ChummeSpace.s5,
        0,
        ChummeSpace.s5,
        MediaQuery.viewInsetsOf(context).bottom + ChummeSpace.s6,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.textPrimary.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                spacing: 12,
                children: [
                  Artwork(
                    imageUrl: song?.coverUrl,
                    size: 48,
                    radius: 10,
                    fallbackKey: song?.title ?? studio.name,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          studio.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.titleSmall?.copyWith(fontSize: 15),
                        ),
                        Text(
                          [?song?.title, '$singing singing'].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodySmall?.copyWith(color: c.textSecondary, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: ChummeSpace.s5),
            Semantics(
              header: true,
              child: Text('Enter the room code', style: t.titleMedium?.copyWith(fontSize: 20)),
            ),
            const SizedBox(height: ChummeSpace.s1),
            Text(
              'This room is private. Ask the host for its 6-character code.',
              style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: ChummeSpace.s5),
            const RoomSectionLabel('ROOM CODE'),
            const SizedBox(height: ChummeSpace.s2),
            TextField(
              controller: _code,
              autofocus: true,
              enabled: !_joining,
              textAlign: TextAlign.center,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.go,
              autocorrect: false,
              style: t.headlineSmall?.copyWith(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                letterSpacing: 8,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                TextInputFormatter.withFunction(
                  (old, value) => value.copyWith(text: value.text.toUpperCase()),
                ),
                LengthLimitingTextInputFormatter(_length),
              ],
              // Fixing the code clears the error.
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: 'ABC123',
                counterText: '',
                semanticCounterText: '',
                filled: true,
                fillColor: error == null
                    ? c.textPrimary.withValues(alpha: 0.04)
                    : ChummePalette.coral400.withValues(alpha: 0.08),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                enabledBorder: error == null
                    ? border(c.textPrimary.withValues(alpha: 0.12), 1)
                    : border(ChummePalette.coral400, 2),
                focusedBorder: border(error == null ? c.brandPrimary : ChummePalette.coral400, 2),
                disabledBorder: border(c.textPrimary.withValues(alpha: 0.12), 1),
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: ChummeSpace.s2),
                child: Semantics(
                  liveRegion: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          PhosphorIconsBold.warningCircle,
                          size: 16,
                          color: ChummePalette.coral400,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          error,
                          style: t.bodySmall?.copyWith(color: ChummePalette.coral400, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: ChummeSpace.s5),
            Row(
              spacing: ChummeSpace.s3,
              children: [
                Expanded(
                  child: ChummeButton(
                    label: 'Cancel',
                    size: ChummeButtonSize.lg,
                    variant: ChummeButtonVariant.secondary,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                Expanded(
                  child: ChummeButton(
                    label: 'Join room',
                    size: ChummeButtonSize.lg,
                    loading: _joining,
                    onPressed: _complete ? _submit : null,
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
