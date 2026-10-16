import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/router.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/studio_repository.dart';
import '../providers/karaoke_controller.dart';
import '../providers/karaoke_state.dart';
import '../widgets/karaoke/coach_marks.dart';
import '../widgets/karaoke/countdown_overlay.dart';
import '../widgets/karaoke/karaoke_footer.dart';
import '../widgets/karaoke/karaoke_status_views.dart';
import '../widgets/karaoke/karaoke_tour.dart';
import '../widgets/karaoke/lyrics_stage.dart';
import '../widgets/karaoke/recording_controls.dart';
import '../widgets/karaoke/recording_header.dart';
import '../widgets/karaoke/session_status_strip.dart';
import '../widgets/karaoke/song_queue_sheet.dart';

/// The karaoke screen: the room's song, its lyrics, and the controls to sing
/// along and record. Port of RN `LyricsRecordingScreen`
/// (`crowdsinging-record/components/LyricsRecordingScreen.tsx`).
///
/// What each role sees:
/// - **Host** (picked the song): the record button with Retake, Preview and
///   Save once a take exists, Next song, the "Up next" chip, singer requests,
///   and a progress bar they can drag.
/// - **Singer**: the same stage, with Queue and My Songs in place of the host's
///   buttons. Their microphone starts when the host's take does.
/// - **Listener**: the track and lyrics, the queue, and Request to Sing.
///
/// While this device is performing, the screen clears down to the lyrics
/// ("stage mode"). Show brings the controls back for 4s (never auto-hidden
/// with a screen reader on).
///
/// The Singer's My Songs button opens My Recordings over this screen, as RN
/// does; the studio stays joined underneath.
class LyricsRecordingScreen extends ConsumerStatefulWidget {
  const LyricsRecordingScreen({super.key, required this.args});

  final KaraokeArgs args;

  @override
  ConsumerState<LyricsRecordingScreen> createState() => _LyricsRecordingScreenState();
}

class _LyricsRecordingScreenState extends ConsumerState<LyricsRecordingScreen> {
  static const _autoHide = Duration(seconds: 4);

  late final _provider = karaokeControllerProvider(widget.args);
  late final KaraokeController _controller = ref.read(_provider.notifier);
  StreamSubscription<KaraokeEvent>? _events;

  final _tourKeys = KaraokeTourKeys();
  final _toursChecked = <KaraokeTour>{};
  bool _touring = false;

  bool _chromeRestored = false;
  Timer? _hideTimer;
  bool _requestsOpen = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    // The layout has no landscape variant.
    unawaited(SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]));
    _events = _controller.events.listen(_onEvent);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _events?.cancel();
    unawaited(SystemChrome.setPreferredOrientations(const []));
    super.dispose();
  }

  // ── Stage mode ──

  void _armAutoHide() {
    _hideTimer?.cancel();
    // Controls vanishing under a screen reader's focus would strand it.
    if (MediaQuery.accessibleNavigationOf(context)) return;
    _hideTimer = Timer(_autoHide, () {
      if (mounted) setState(() => _chromeRestored = false);
    });
  }

  void _restoreChrome() {
    setState(() => _chromeRestored = true);
    _armAutoHide();
  }

  // ── Events from the controller ──

  void _onEvent(KaraokeEvent event) {
    if (!mounted) return;
    switch (event) {
      case KaraokeNotice():
        _toast(event);
      case KaraokePrompt():
        unawaited(_prompt(event));
      case InvalidKeyEvent():
        unawaited(
          showInvalidKeyDialog(context).then((_) {
            if (mounted) _exit();
          }),
        );
      case StudioClosedEvent():
        // The messenger outlives this screen, so the banner shows on the tab
        // we land on.
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(_snack(title: 'Studio Closed', message: event.message));
        context.go(Routes.collab);
      case AnnounceEvent():
        unawaited(
          SemanticsService.sendAnnouncement(
            View.of(context),
            event.message,
            Directionality.of(context),
          ),
        );
    }
  }

  SnackBar _snack({String? title, required String message}) => SnackBar(
    content: title == null
        ? Text(message)
        : Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$title\n',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: message),
              ],
            ),
          ),
  );

  void _toast(KaraokeNotice notice) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(_snack(title: notice.title, message: notice.message));

  Future<void> _prompt(KaraokePrompt p) async {
    final ok = await _confirm(
      title: p.title,
      message: p.message,
      confirmText: p.confirmText,
      cancelText: p.cancelText,
    );
    if (!ok || !mounted) return;
    switch (p.action) {
      case PromptAction.leave:
        _exit();
      case PromptAction.home:
        context.go(Routes.collab);
      case PromptAction.becomeSinger:
        _controller.becomeSinger();
    }
  }

  /// Back, or the Collab tab when this screen was opened with nowhere to go
  /// back to.
  void _exit() => context.canPop() ? context.pop() : context.go(Routes.collab);

  /// RN `ConfirmModal`.
  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmText,
    String cancelText = 'Cancel',
    bool destructive = false,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelText),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              confirmText,
              style: destructive ? const TextStyle(color: ChummePalette.coral400) : null,
            ),
          ),
        ],
      ),
    );
    return ok == true;
  }

  // ── Actions ──

  /// The host closes the room for everyone; others just leave. Anything that
  /// would lose audio (a take under way, the host's unsaved takes) asks first.
  Future<void> _handleBack() async {
    final args = widget.args;
    final state = ref.read(_provider);
    if (!args.hasStudio) return _exit();
    if (_closing) return;

    if (args.startedHere) {
      final unsaved = state.takes.length;
      final losses = [
        if (state.isRecording) 'The take in progress will be lost.',
        if (unsaved > 0) '$unsaved unsaved take${unsaved == 1 ? '' : 's'} will be lost.',
      ];
      final ok = await _confirm(
        title: 'Close Studio',
        message: [
          'Are you sure? Everyone will be disconnected, and the room will be deleted.',
          ...losses,
        ].join(' '),
        confirmText: 'Close',
        destructive: true,
      );
      if (!ok || !mounted) return;
      _closing = true;
      await _controller.closeStudio();
      if (mounted) context.go(Routes.collab);
      return;
    }

    if (state.isRecording) {
      final ok = await _confirm(
        title: 'Leave the take?',
        message: 'You are recording right now. Leaving stops your take and it will be lost.',
        confirmText: 'Leave',
        destructive: true,
      );
      if (!ok || !mounted) return;
    }
    _controller.leave();
    _exit();
  }

  Future<void> _handleNextSong(KaraokeState state) async {
    final next = state.queue.firstOrNull;
    if (next == null) return;
    final unsaved = state.takes.length;
    final ok = await _confirm(
      title: 'Next song',
      message: unsaved > 0
          ? 'Switch to "${next.title}"? $unsaved unsaved take${unsaved == 1 ? '' : 's'} will be lost.'
          : 'Switch to "${next.title}"?',
      confirmText: 'Switch',
      destructive: unsaved > 0,
    );
    // Advance in place: leaving this screen would close the host's room.
    if (ok && mounted) _controller.playNext();
  }

  Future<void> _handleRetake(KaraokeState state) async {
    final n = state.takes.length;
    final ok = await _confirm(
      title: 'Discard takes?',
      message: "Discard all $n take${n == 1 ? '' : 's'}? This can't be undone.",
      confirmText: 'Discard',
      destructive: true,
    );
    if (ok && mounted) _controller.retake();
  }

  Future<void> _handleDeleteLastTake(KaraokeState state) async {
    final remaining = state.takes.length - 1;
    final ok = await _confirm(
      title: 'Delete last take?',
      message: remaining > 0
          ? 'Your $remaining earlier take${remaining == 1 ? '' : 's'} will be kept.'
          : 'This is your only take.',
      confirmText: 'Delete',
      destructive: true,
    );
    if (ok && mounted) _controller.deleteLastTake();
  }

  void _openQueue() => unawaited(showSongQueueSheet(context, args: widget.args));

  void _myRecordings() => unawaited(context.push(Routes.myRecordings));

  // ── Tours ──

  void _checkTour(KaraokeState s) {
    // Never interrupt a take or its countdown; the tour waits for quiet.
    if (s.isLoading || s.song == null || s.isRecording || s.isCountingDown || _touring) return;
    final tour = KaraokeTour.forRole(s.role);
    if (!_toursChecked.add(tour)) return;
    unawaited(_autoStartTour(tour));
  }

  Future<void> _autoStartTour(KaraokeTour tour) async {
    var shown = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(tour.prefsKey) ?? false) {
        shown = true; // nothing to show; stay checked
        return;
      }
      // Let the layout settle so the first spotlight lands on the right spot.
      await Future<void>.delayed(const Duration(milliseconds: 650));
      if (!mounted) return;
      final s = ref.read(_provider);
      if (s.isRecording || s.isCountingDown || KaraokeTour.forRole(s.role) != tour || _touring) {
        return;
      }
      shown = true;
      await _startTour(tour);
    } on Object {
      // Storage unavailable only costs the user the auto-shown tour.
      shown = true;
    } finally {
      // Interrupted before it showed: the next quiet moment tries again.
      if (!shown) _toursChecked.remove(tour);
    }
  }

  Future<void> _startTour(KaraokeTour tour) async {
    if (!mounted || _touring) return;
    _touring = true;
    try {
      await showCoachMarks(context, karaokeTourSteps(tour, _tourKeys));
    } finally {
      _touring = false;
    }
    try {
      await (await SharedPreferences.getInstance()).setBool(tour.prefsKey, true);
    } on Object {
      // It just shows again next time.
    }
  }

  // ── Build ──

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(_provider);

    ref.listen(_provider.select((s) => s.isRecording), (was, now) {
      if (now) {
        if (ref.read(_provider).isPerformer) {
          unawaited(
            SemanticsService.sendAnnouncement(
              View.of(context),
              'Recording',
              Directionality.of(context),
            ),
          );
        }
      } else {
        // Every take starts with the chrome hidden.
        _hideTimer?.cancel();
        if (_chromeRestored) setState(() => _chromeRestored = false);
      }
    });
    ref.listen(_provider, (_, next) => _checkTour(next));
    // Requests wait for the take to end, and the panel never stays open empty.
    ref.listen(_provider.select((s) => (s.singerRequests.isEmpty, s.lockedForTake)), (_, now) {
      if ((now.$1 || now.$2) && _requestsOpen) setState(() => _requestsOpen = false);
    });

    // Back is guarded in every state: leaving can close the host's room.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_handleBack());
      },
      child: _body(context, state),
    );
  }

  Widget _body(BuildContext context, KaraokeState state) {
    final args = widget.args;
    final size = MediaQuery.sizeOf(context);
    // Small screens drop the artist line, the "Up next" row and the labelled bar.
    final compact = size.height <= 640 || size.width <= 320;
    final isPerformer = state.isPerformer;
    final stageMode = isPerformer && state.isRecording && !_chromeRestored;
    final connected = !args.hasStudio || state.connected;
    final c = context.chumme.colors;

    if (state.isLoading) {
      return KaraokeLoadingView(onBack: _handleBack);
    }
    if (state.error != null || state.song == null) {
      return KaraokeErrorView(error: state.error, onBack: _exit, onRetry: _controller.retryLoad);
    }
    if (state.lyrics.isEmpty) {
      return KaraokeNoLyricsView(
        onBack: _exit,
        onNextInQueue: state.role == StudioRole.producer && state.queue.isNotEmpty
            ? _controller.playNext
            : null,
      );
    }
    final song = state.song!;
    final host = state.role == StudioRole.producer;
    final locked = state.lockedForTake;
    final nextQueued = state.queue.firstOrNull;
    final mode = state.mode;

    // Control slots, per role × mode. Stage mode leaves the side slots empty;
    // with the chrome restored mid-take they come back dimmed and disabled:
    // reassurance, not navigation.
    Widget? startSlot;
    Widget? endSlot;
    Widget? extraSlot;
    if (!stageMode) {
      if (host) {
        startSlot = SlotButton(
          icon: PhosphorIconsBold.arrowCounterClockwise,
          label: 'Retake',
          onPressed: () => _handleRetake(state),
          disabled: locked || state.takes.isEmpty,
          semanticLabel: 'Retake. Discards all ${state.takes.length} takes',
        );
        if (mode == ControlsMode.takeReady) {
          final playing = state.activeTakeId != null;
          extraSlot = SlotButton(
            icon: playing ? PhosphorIconsFill.stop : PhosphorIconsFill.play,
            label: playing ? 'Stop' : 'Preview',
            onPressed: playing ? _controller.stopPreview : _controller.preview,
            busy: state.isPreviewing,
            disabled: state.isSaving,
            semanticLabel: playing ? 'Stop preview' : 'Preview takes',
          );
          endSlot = SaveButton(
            onPressed: _controller.save,
            loading: state.isSaving,
            disabled:
                state.uploadPhase == UploadPhase.uploading ||
                state.uploadPhase == UploadPhase.error,
          );
        } else {
          endSlot = SlotButton(
            icon: PhosphorIconsFill.skipForward,
            label: 'Next song',
            onPressed: () => _handleNextSong(state),
            disabled: locked || nextQueued == null,
            semanticLabel: nextQueued != null
                ? 'Next song: ${nextQueued.title}'
                : 'Next song. The queue is empty',
          );
        }
      } else if (state.role == StudioRole.singer) {
        startSlot = SlotButton(
          icon: PhosphorIconsBold.list,
          label: 'Queue',
          onPressed: _openQueue,
          disabled: locked,
        );
        endSlot = SlotButton(
          icon: PhosphorIconsBold.musicNotes,
          label: 'My Songs',
          onPressed: _myRecordings,
          disabled: locked,
        );
      }
    }

    final performers = state.performers.isNotEmpty
        ? state.performers
        : [
            for (final p in state.participants)
              if (p.isRecording) p.name,
          ];

    final lead = isPerformer && (stageMode || compact);

    return Scaffold(
      backgroundColor: c.bgApp,
      body: Listener(
        // Any touch while the chrome is restored mid-take restarts its
        // auto-hide.
        onPointerDown: (_) {
          if (_chromeRestored && state.isRecording) _armAutoHide();
        },
        child: Stack(
          children: [
            SafeArea(
              child: Column(
                children: [
                  KeyedSubtree(
                    key: _tourKeys.headerArea,
                    child: RecordingHeader(
                      songTitle: song.title,
                      artist: song.artist,
                      coverUrl: song.coverUrl,
                      connected: connected,
                      participants: state.participants,
                      onBack: _handleBack,
                      inviteCode: args.keyPassword,
                      studioId: args.studioId,
                      onPreview: _controller.preview,
                      isPreviewing: state.isPreviewing,
                      canPreview: host && state.takes.isNotEmpty,
                      liveBadgeKey: _tourKeys.liveBadge,
                      menuButtonKey: _tourKeys.menuButton,
                      onDeleteLastTake: host && state.takes.firstOrNull?.fileId != null
                          ? () => _handleDeleteLastTake(state)
                          : null,
                      onShowTutorial: () => _startTour(KaraokeTour.forRole(state.role)),
                      stageMode: stageMode,
                      lockActions: locked,
                      onRestoreChrome: _restoreChrome,
                      compact: compact,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: ChummeSpace.s1),
                    child: Column(
                      children: [
                        KeyedSubtree(
                          key: _tourKeys.statusStrip,
                          child: SessionStatusStrip(
                            role: state.role,
                            connected: connected,
                            hasConnected: state.hasConnected,
                            uploadPhase: state.uploadPhase,
                            uploadMessage: state.uploadMessage,
                            isSaving: state.isSaving,
                            isCountingDown: state.isCountingDown,
                            countdownSeconds: state.countdownSeconds,
                            isRecording: state.isRecording,
                            recordingTimeLabel: formatClock(state.recordingSeconds),
                            performerNames: performers,
                            participantCount: state.participants.length,
                            hostName: state.hostName,
                            takeCount: state.takes.length,
                            requests: locked ? const [] : state.singerRequests,
                            requestsOpen: _requestsOpen,
                            onToggleRequests: () => setState(() => _requestsOpen = !_requestsOpen),
                            isPreviewPlaying: state.activeTakeId != null,
                            isPreparingPreview: state.isPreviewing,
                            onStopPreview: _controller.stopPreview,
                            onRetryUpload: _controller.retryUpload,
                          ),
                        ),
                        if (_requestsOpen && !locked && host)
                          SingerRequestPanel(
                            requests: state.singerRequests,
                            onApprove: _controller.approveSinger,
                            onDeny: _controller.denySinger,
                          ),
                      ],
                    ),
                  ),
                  // The lyrics take every remaining point of height.
                  Expanded(
                    child: KeyedSubtree(
                      key: _tourKeys.lyricsStage,
                      child: LyricsStage(
                        lyrics: state.lyrics,
                        position: _controller.positionMs,
                        onLineChange: _controller.onLineChange,
                        isRecording: state.isRecording,
                        metering: _controller.metering,
                        visualizerOpacity: stageMode ? 0.08 : 0.15,
                      ),
                    ),
                  ),
                  SyncedProgressBar(
                    position: _controller.positionMs,
                    duration: state.duration,
                    // Seeking moves the room's track, so only the idle host
                    // may.
                    interactive: host && !locked,
                    thin: lead,
                    onSeek: _controller.seek,
                  ),
                  if (isPerformer) ...[
                    KeyedSubtree(
                      key: _tourKeys.controlsArea,
                      child: RecordingControls(
                        mode: mode,
                        isActive: state.isRecording || state.isPlaying,
                        isLoaded: state.isLoaded,
                        onRecordToggle: _controller.toggleRecord,
                        start: startSlot,
                        end: endSlot,
                        extra: extraSlot,
                      ),
                    ),
                    if (!compact)
                      ExcludeSemantics(
                        excluding: stageMode,
                        child: IgnorePointer(
                          ignoring: stageMode,
                          child: AnimatedOpacity(
                            opacity: stageMode ? 0 : 1,
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 180),
                            child: ContextRow(
                              upNextTitle: nextQueued?.title,
                              queueCount: state.queue.length,
                              onOpenQueue: _openQueue,
                              disabled: locked,
                            ),
                          ),
                        ),
                      ),
                  ] else
                    ListenerFooter(
                      areaKey: _tourKeys.listenerArea,
                      queueKey: _tourKeys.listenerQueue,
                      requestKey: _tourKeys.listenerRequest,
                      queueCount: state.queue.length,
                      onOpenQueue: _openQueue,
                      hasRequestedSinger: state.hasRequestedSinger,
                      onRequestSing: _controller.requestSinger,
                      onCancelRequest: _controller.cancelSingerRequest,
                    ),
                ],
              ),
            ),
            // Performers only: listeners see the countdown in the strip.
            if (state.isCountingDown && isPerformer)
              CountdownOverlay(
                seconds: state.countdownSeconds,
                onComplete: _controller.onCountdownComplete,
                onCancel: host && args.hasStudio ? _controller.cancelCountdown : null,
              ),
          ],
        ),
      ),
    );
  }
}
