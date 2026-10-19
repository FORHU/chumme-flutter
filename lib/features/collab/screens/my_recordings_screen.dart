import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/music_models.dart';
import '../data/music_records.dart';
import '../providers/player_controller.dart';
import '../widgets/artwork.dart';
import '../widgets/library_widgets.dart';
import '../widgets/options_sheet.dart';
import '../widgets/seek_bar.dart';

/// Plays recordings on this screen; its own player, so the music player's
/// track stays loaded underneath.
final recordingPlayerProvider = Provider.autoDispose<AudioEngine>((ref) {
  final engine = JustAudioEngine();
  ref.onDispose(engine.dispose);
  return engine;
});

/// The signed-in user's saved recordings, each playable in place, with
/// delete and share. Port of RN `app/(tabs)/collaboration/recordings.tsx`
/// with `MusicRecordsList` and `MusicRecordCard`.
///
/// One recording plays at a time: starting another stops the first, as RN's
/// `shouldStop` does. Share copies a link with a line of text, since the app
/// has no system share sheet yet (`share_plus` isn't a dependency).
class MyRecordingsScreen extends ConsumerStatefulWidget {
  const MyRecordingsScreen({super.key});

  @override
  ConsumerState<MyRecordingsScreen> createState() => _MyRecordingsScreenState();
}

class _MyRecordingsScreenState extends ConsumerState<MyRecordingsScreen> {
  late final AudioEngine _engine = ref.read(recordingPlayerProvider);
  final _subs = <StreamSubscription<Object?>>[];

  /// The recording loaded into the player; it shows the seek bar.
  String? _activeId;
  bool _playing = false;
  final _position = ValueNotifier(Duration.zero);
  final _duration = ValueNotifier(Duration.zero);

  /// Bumped per load, so a slow load that's been superseded doesn't play.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _subs
      ..add(_engine.positions.listen((p) => _position.value = p))
      ..add(
        _engine.durations.listen((d) {
          if (d != null && d > Duration.zero) _duration.value = d;
        }),
      )
      ..add(
        _engine.completions.listen((_) {
          if (mounted) setState(() => _playing = false);
        }),
      );
  }

  @override
  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _position.dispose();
    _duration.dispose();
    super.dispose();
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _toggle(MusicRecording recording) async {
    unawaited(HapticFeedback.lightImpact());
    if (recording.id == _activeId) {
      if (_playing) {
        setState(() => _playing = false);
        await _engine.pause();
        return;
      }
      // A take that ran to the end would have nothing left to play; replay
      // it from the top instead. RN `END_OF_TRACK_EPSILON_SECONDS`.
      final total = _duration.value;
      if (total > Duration.zero && _position.value >= total - const Duration(milliseconds: 250)) {
        await _engine.seek(Duration.zero);
      }
      setState(() => _playing = true);
      await _engine.play();
      return;
    }

    final url = recording.audioUrl;
    if (url == null) {
      _say('No recording URL available');
      return;
    }
    // Two players at once would sing over each other.
    final music = ref.read(playerProvider);
    if (music.isPlaying) ref.read(playerProvider.notifier).togglePlay();

    final generation = ++_generation;
    if (_playing) await _engine.pause();
    _position.value = Duration.zero;
    _duration.value = Duration(milliseconds: ((recording.durationSeconds ?? 0) * 1000).round());
    setState(() {
      _activeId = recording.id;
      _playing = true;
    });
    try {
      final length = await _engine.load(url);
      if (generation != _generation || !mounted) return;
      if (length != null && length > Duration.zero) _duration.value = length;
      await _engine.play();
    } on Object catch (e, st) {
      Log.error('[MyRecordings] Playback failed', e, st);
      if (generation != _generation || !mounted) return;
      setState(() {
        _activeId = null;
        _playing = false;
      });
      _say('Failed to play recording');
    }
  }

  Future<void> _seek(Duration to) async {
    final total = _duration.value;
    await _engine.seek(to > total ? total : to);
  }

  Future<void> _stopIfActive(String id) async {
    if (_activeId != id) return;
    _generation++;
    setState(() {
      _activeId = null;
      _playing = false;
    });
    await _engine.pause();
  }

  Future<void> _confirmDelete(MusicRecording recording) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Recording'),
        content: const Text(
          'Are you sure you want to delete this recording? This action cannot be undone.',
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

    await _stopIfActive(recording.id);
    try {
      await ref.read(myRecordingsProvider.notifier).delete(recording.id);
      unawaited(HapticFeedback.mediumImpact());
      if (mounted) _say('Recording deleted successfully');
    } on Object catch (e, st) {
      Log.error('[MyRecordings] Delete failed', e, st);
      if (mounted) _say(e is ApiException ? e.message : 'Failed to delete recording');
    }
  }

  Future<void> _share(MusicRecording recording) async {
    final url = recording.audioUrl;
    if (url == null) {
      _say('No recording URL available');
      return;
    }
    await Clipboard.setData(
      ClipboardData(text: 'Check out my recording of "${recording.title}" on Chumme! $url'),
    );
    unawaited(HapticFeedback.lightImpact());
    if (mounted) _say('Link copied. Paste it anywhere to share.');
  }

  void _options(MusicRecording recording) {
    unawaited(HapticFeedback.mediumImpact());
    unawaited(
      showOptionsSheet(
        context,
        title: recording.title,
        subtitle: recording.artist,
        artworkUrl: recording.coverUrl,
        actions: [
          SheetAction(
            icon: PhosphorIconsRegular.link,
            label: 'Copy share link',
            onPressed: () => _share(recording),
          ),
          SheetAction(
            icon: PhosphorIconsRegular.trash,
            label: 'Delete',
            destructive: true,
            onPressed: () => _confirmDelete(recording),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final records = ref.watch(myRecordingsProvider);
    final items = records.value ?? const <MusicRecording>[];
    final notifier = ref.read(myRecordingsProvider.notifier);

    final Widget list;
    if (records.isLoading && !records.hasValue) {
      list = const _Message(loading: true);
    } else if (items.isEmpty && records.hasError) {
      // The banner says why; "no recordings" would be a claim it can't make.
      list = const SizedBox.shrink();
    } else if (items.isEmpty) {
      list = const _Message(loading: false);
    } else {
      list = ListView.builder(
        padding: const EdgeInsets.all(20),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length,
        itemBuilder: (context, i) {
          final r = items[i];
          final active = r.id == _activeId;
          return _RecordingCard(
            key: ValueKey(r.id),
            recording: r,
            playing: active && _playing,
            active: active,
            position: _position,
            duration: _duration,
            onPlayPause: () => _toggle(r),
            onSeek: _seek,
            onDelete: () => _confirmDelete(r),
            onOptions: () => _options(r),
          );
        },
      );
    }

    return Scaffold(
      body: ChummeAmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ChummeSpace.s4,
                  ChummeSpace.s2,
                  ChummeSpace.s4,
                  ChummeSpace.s3,
                ),
                child: Row(
                  children: [
                    ChummeIconButton(
                      size: 44,
                      tone: ChummeIconButtonTone.ghost,
                      semanticLabel: 'Go back',
                      onPressed: () => context.pop(),
                      icon: const Icon(PhosphorIconsBold.arrowLeft),
                    ),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: ChummeSpace.s2,
                        children: [
                          const ChummeIconTile(
                            size: 30,
                            icon: Icon(PhosphorIconsRegular.microphone),
                          ),
                          Flexible(
                            child: Semantics(
                              header: true,
                              child: Text(
                                'My Recordings',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.titleLarge,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Balances the back button, so the title sits centred.
                    const SizedBox(width: 44),
                  ],
                ),
              ),
              if (records.error case final error?)
                LoadErrorBanner(
                  error: error,
                  onRetry: notifier.refresh,
                  fallback: 'Could not load your recordings.',
                ),
              Expanded(
                child: RefreshIndicator(
                  color: c.brandPrimary,
                  onRefresh: notifier.refresh,
                  child: list is ListView
                      ? list
                      // Pull-to-refresh needs something scrollable, even when
                      // there's nothing to list.
                      : LayoutBuilder(
                          builder: (context, box) => SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minHeight: box.maxHeight),
                              child: Center(child: list),
                            ),
                          ),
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

/// Loading, or nothing recorded yet. RN `MusicRecordsList.renderEmpty`.
class _Message extends StatelessWidget {
  const _Message({required this.loading});

  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    if (loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 80),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: ChummeSpace.s4,
          children: [
            CircularProgressIndicator(color: c.brandPrimary),
            Text(
              'Loading recordings...',
              style: t.bodyMedium?.copyWith(color: ChummePalette.white.withValues(alpha: 0.5)),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 80, horizontal: ChummeSpace.s5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: ChummePalette.pinkLegacy.withValues(alpha: 0.08),
              shape: BoxShape.circle,
              border: Border.all(color: ChummePalette.pinkLegacy.withValues(alpha: 0.1)),
            ),
            child: Icon(
              PhosphorIconsRegular.microphone,
              size: 48,
              color: ChummePalette.pinkLegacy.withValues(alpha: 0.4),
            ),
          ),
          const SizedBox(height: ChummeSpace.s6),
          Text('No Recordings Yet', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: ChummeSpace.s2),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Text(
              'Start recording your favorite songs!',
              textAlign: TextAlign.center,
              style: t.bodyMedium?.copyWith(
                color: ChummePalette.white.withValues(alpha: 0.6),
                height: 20 / 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One recording: cover with a play button, the song, its length and age,
/// and delete. Long-press (or the screen reader's custom action) opens the
/// options. Once it's playing, a seek bar opens under it. RN
/// `MusicRecordCard`.
class _RecordingCard extends StatelessWidget {
  const _RecordingCard({
    super.key,
    required this.recording,
    required this.playing,
    required this.active,
    required this.position,
    required this.duration,
    required this.onPlayPause,
    required this.onSeek,
    required this.onDelete,
    required this.onOptions,
  });

  final MusicRecording recording;
  final bool playing;

  /// Loaded into the player: the seek bar shows.
  final bool active;
  final ValueListenable<Duration> position;
  final ValueListenable<Duration> duration;
  final VoidCallback onPlayPause;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onDelete;
  final VoidCallback onOptions;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final r = recording;
    final white = ChummePalette.white;
    final length = formatSeconds(r.durationSeconds).ifEmpty('0:00');
    final age = r.createdAt == null ? null : formatRecordingDate(r.createdAt!, clock.now());
    final meta = [length, ?age].join('  ·  ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: white.withValues(alpha: 0.04),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: white.withValues(alpha: 0.06)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onLongPress: onOptions,
          // Taps belong to the buttons; the card itself only long-presses.
          excludeFromSemantics: true,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    SizedBox.square(
                      dimension: 52,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Artwork(imageUrl: r.coverUrl, size: 52, radius: 10, fallbackKey: r.title),
                          Semantics(
                            button: true,
                            label: '${playing ? 'Pause' : 'Play'} ${r.title}',
                            excludeSemantics: true,
                            child: GestureDetector(
                              onTap: onPlayPause,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: ChummePalette.black.withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Center(
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color:
                                          (playing
                                                  ? ChummePalette.violet500
                                                  : ChummePalette.pinkLegacy)
                                              .withValues(alpha: 0.85),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      playing ? PhosphorIconsFill.pause : PhosphorIconsFill.play,
                                      size: 16,
                                      color: white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Semantics(
                        label: '${r.title} by ${r.artist}, $length${age == null ? '' : ', $age'}',
                        hint: 'Double tap and hold for recording options',
                        customSemanticsActions: {
                          const CustomSemanticsAction(label: 'Recording options'): onOptions,
                        },
                        excludeSemantics: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.titleSmall?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              r.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.bodySmall?.copyWith(
                                fontSize: 13,
                                color: white.withValues(alpha: 0.5),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.bodySmall?.copyWith(
                                fontSize: 12,
                                color: white.withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    ChummeIconButton(
                      size: 32,
                      tone: ChummeIconButtonTone.ghost,
                      semanticLabel: 'Delete ${r.title}',
                      onPressed: onDelete,
                      icon: Icon(
                        PhosphorIconsRegular.trash,
                        size: 18,
                        color: ChummePalette.red450.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
                if (active)
                  Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.only(top: 10),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: white.withValues(alpha: 0.06))),
                    ),
                    child: ListenableBuilder(
                      listenable: Listenable.merge([position, duration]),
                      builder: (context, _) => SeekBar(
                        position: position.value,
                        duration: duration.value,
                        onSeek: onSeek,
                      ),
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

/// How long ago a recording was made: Today, Yesterday, `3 days ago`,
/// `2 weeks ago`, then the date (`Mar 4`, with the year when it isn't this
/// one). RN `formatDate` in `MusicRecordCard`, which counts whole 24-hour
/// spans rather than calendar days.
String formatRecordingDate(DateTime date, DateTime now) {
  final days = now.difference(date).inHours ~/ 24;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 7) return '$days days ago';
  if (days < 30) {
    final weeks = days ~/ 7;
    return '$weeks week${weeks > 1 ? 's' : ''} ago';
  }
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final local = date.toLocal();
  final base = '${months[local.month - 1]} ${local.day}';
  return local.year == now.toLocal().year ? base : '$base, ${local.year}';
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
