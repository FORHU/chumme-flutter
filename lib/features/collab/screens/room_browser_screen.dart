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
import '../providers/studio_providers.dart';
import '../widgets/collab_loading_splash.dart';
import '../widgets/create_room_form.dart';
import '../widgets/options_sheet.dart';
import '../widgets/room_browser/room_code_sheet.dart';
import '../widgets/room_browser/room_list.dart';
import '../widgets/room_browser/room_row.dart';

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
            RoomCodeSheet(studio: studio, song: song, join: (code) => _tryJoin(studio, code)),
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
    subtitle: song == null ? null : roomSongLine(song),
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
                      _Tab.rooms => RoomList(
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
