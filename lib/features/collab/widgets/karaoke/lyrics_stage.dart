import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../data/lyrics_models.dart';

/// `83` → `01:23`. RN `formatTime` in `useRecordingControls`.
String formatClock(num seconds) {
  final total = seconds.isNaN || seconds < 0 ? 0 : seconds.floor();
  return '${(total ~/ 60).toString().padLeft(2, '0')}:${(total % 60).toString().padLeft(2, '0')}';
}

/// The lyrics, filling the stage, with a faint level meter along the bottom
/// while a take runs. Nothing is laid over the lyrics. RN `LyricsStage`.
class LyricsStage extends StatelessWidget {
  const LyricsStage({
    super.key,
    required this.lyrics,
    required this.position,
    required this.onLineChange,
    required this.isRecording,
    required this.metering,
    required this.visualizerOpacity,
  });

  final List<LyricLine> lyrics;
  final ValueListenable<int> position;
  final ValueChanged<int> onLineChange;
  final bool isRecording;
  final ValueListenable<double> metering;

  /// Ambient only: 0.15 with the full chrome, 0.08 in stage mode.
  final double visualizerOpacity;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 220),
      child: ClipRect(
        child: Stack(
          children: [
            Positioned.fill(
              child: SyncedLyrics(lyrics: lyrics, position: position, onLineChange: onLineChange),
            ),
            if (isRecording)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 60,
                child: ExcludeSemantics(
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: visualizerOpacity,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: VoiceVisualizer(metering: metering),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Follows the backing track's position and tells which line is current. It
/// listens to the position itself, so the ~10 updates a second rebuild only
/// this, and only when the line changes. RN `SyncedLyricsPlayer`.
class SyncedLyrics extends StatefulWidget {
  const SyncedLyrics({
    super.key,
    required this.lyrics,
    required this.position,
    required this.onLineChange,
  });

  final List<LyricLine> lyrics;
  final ValueListenable<int> position;
  final ValueChanged<int> onLineChange;

  @override
  State<SyncedLyrics> createState() => _SyncedLyricsState();
}

class _SyncedLyricsState extends State<SyncedLyrics> {
  int _index = -1;

  int _current() => currentLyricIndex(widget.lyrics, widget.position.value);

  @override
  void initState() {
    super.initState();
    widget.position.addListener(_onPosition);
    _index = _current();
    if (_index != -1) {
      // The first line is up before anyone is told, so tell them once built.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onLineChange(_index);
      });
    }
  }

  @override
  void didUpdateWidget(SyncedLyrics old) {
    super.didUpdateWidget(old);
    if (old.position != widget.position) {
      old.position.removeListener(_onPosition);
      widget.position.addListener(_onPosition);
    }
    // New lyrics (the timed ones arrived): find the line again, in this build.
    if (!identical(old.lyrics, widget.lyrics)) {
      final index = _current();
      if (index != -1) _index = index;
    }
  }

  @override
  void dispose() {
    widget.position.removeListener(_onPosition);
    super.dispose();
  }

  void _onPosition() {
    final index = _current();
    if (index == -1 || index == _index || !mounted) return;
    setState(() => _index = index);
    widget.onLineChange(index);
  }

  @override
  Widget build(BuildContext context) => LyricsDisplay(lyrics: widget.lyrics, currentIndex: _index);
}

/// The lines, current one large and bright, the rest falling away. Scrolls to
/// the current line; touching the list pauses that for 3s. RN `LyricsDisplay`.
class LyricsDisplay extends StatefulWidget {
  const LyricsDisplay({super.key, required this.lyrics, required this.currentIndex});

  final List<LyricLine> lyrics;
  final int currentIndex;

  @override
  State<LyricsDisplay> createState() => _LyricsDisplayState();
}

class _LyricsDisplayState extends State<LyricsDisplay> {
  final _scroll = ScrollController();
  final _keys = <int, GlobalKey>{};
  bool _userScrolling = false;
  int _lastScrolledIndex = -1;
  Timer? _resume;

  /// Where the current line rests, as a share of the screen height.
  static const _anchor = 0.28;

  @override
  void didUpdateWidget(LyricsDisplay old) {
    super.didUpdateWidget(old);
    if (old.currentIndex != widget.currentIndex) _scrollToCurrent();
  }

  @override
  void dispose() {
    _resume?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToCurrent() {
    final index = widget.currentIndex;
    if (index < 0 || _userScrolling || index == _lastScrolledIndex) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final box = _keys[index]?.currentContext?.findRenderObject();
      if (box == null) return;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport == null) return;
      _lastScrolledIndex = index;
      final top = viewport.getOffsetToReveal(box, 0).offset;
      final target = (top - MediaQuery.sizeOf(context).height * _anchor).clamp(
        0.0,
        _scroll.position.maxScrollExtent,
      );
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(target);
      } else {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  bool _onScroll(ScrollNotification n) {
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _resume?.cancel();
      _userScrolling = true;
    } else if (n is ScrollEndNotification && _userScrolling) {
      _resume?.cancel();
      _resume = Timer(const Duration(seconds: 3), () {
        if (!mounted) return;
        _userScrolling = false;
        // Let it scroll back to the current line.
        _lastScrolledIndex = -1;
        _scrollToCurrent();
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final height = MediaQuery.sizeOf(context).height;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    if (widget.lyrics.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 100),
        child: Align(
          alignment: Alignment.topCenter,
          child: Text(
            '♪ Waiting for lyrics...',
            textAlign: TextAlign.center,
            style: t.bodyLarge?.copyWith(fontSize: ChummeType.subtitle, color: c.textSecondary),
          ),
        ),
      );
    }

    // Opacity falls off with distance, and faster for lines already sung.
    double opacityFor(int index) {
      final past = index < widget.currentIndex;
      return switch ((index - widget.currentIndex).abs()) {
        0 => 1,
        1 => past ? 0.3 : 0.5,
        2 => past ? 0.18 : 0.3,
        _ => past ? 0.1 : 0.18,
      };
    }

    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: height * _anchor),
                for (final (i, line) in widget.lyrics.indexed)
                  KeyedSubtree(
                    key: _keys.putIfAbsent(i, GlobalKey.new),
                    child: AnimatedOpacity(
                      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
                      opacity: opacityFor(i),
                      child: Padding(
                        padding: EdgeInsets.only(bottom: i == widget.currentIndex ? 14 : 8),
                        child: Text(
                          line.text,
                          style: TextStyle(
                            fontFamily: ChummeType.family,
                            fontSize: i == widget.currentIndex
                                ? ChummeType.displayMd
                                : ChummeType.subtitle,
                            fontWeight: i == widget.currentIndex
                                ? FontWeight.w700
                                : (i - widget.currentIndex).abs() <= 1
                                ? FontWeight.w500
                                : FontWeight.w400,
                            color: i == widget.currentIndex
                                ? c.textPrimary
                                : c.textPrimary.withValues(alpha: 0.85),
                          ),
                        ),
                      ),
                    ),
                  ),
                SizedBox(height: height * 0.45),
              ],
            ),
          ),
        ),
        // Fades on the screen's own ground, so the edges blend in.
        Positioned(top: 0, left: 0, right: 0, height: 80, child: _Fade(color: c.bgApp, down: true)),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 80,
          child: _Fade(color: c.bgApp, down: false),
        ),
      ],
    );
  }
}

class _Fade extends StatelessWidget {
  const _Fade({required this.color, required this.down});

  final Color color;

  /// Solid at the top, clear at the bottom.
  final bool down;

  @override
  Widget build(BuildContext context) {
    final stops = [
      color.withValues(alpha: 0.95),
      color.withValues(alpha: 0.5),
      color.withValues(alpha: 0),
    ];
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: down ? stops : stops.reversed.toList(),
          ),
        ),
      ),
    );
  }
}

/// Bars that rise with the microphone level, tallest in the middle. RN
/// `VoiceVisualizer`.
class VoiceVisualizer extends StatelessWidget {
  const VoiceVisualizer({super.key, required this.metering, this.barCount = 40});

  /// dBFS, about -160 to 0.
  final ValueListenable<double> metering;
  final int barCount;

  static final _random = math.Random();

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return SizedBox(
      height: 40,
      child: ValueListenableBuilder<double>(
        valueListenable: metering,
        builder: (_, db, _) {
          // Voice sits around -45..-5 dB; below that is the room.
          final level = ((db.clamp(-45.0, -5.0) + 45) / 40).toDouble();
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            spacing: 4,
            children: [
              for (var i = 0; i < barCount; i++)
                () {
                  final variance = math.sin(i / (barCount - 1) * math.pi);
                  final jitter = 0.8 + _random.nextDouble() * 0.4;
                  final h = 6 + level * 34 * variance * jitter;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 100),
                    width: 4,
                    height: h,
                    decoration: BoxDecoration(
                      color: c.brandPrimary.withValues(
                        alpha: (0.6 + (h - 10) / 30 * 0.4).clamp(0.6, 1.0),
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  );
                }(),
            ],
          );
        },
      ),
    );
  }
}

/// Where the song is. Only the idle host can drag it, since moving the track
/// moves it for everyone; to others it's a read-only bar. [thin] is a 2dp line
/// with no labels, for stage mode and small screens. RN `ProgressBar`.
class SyncedProgressBar extends StatefulWidget {
  const SyncedProgressBar({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
    required this.interactive,
    required this.thin,
  });

  final ValueListenable<int> position;
  final Duration duration;
  final ValueChanged<int> onSeek;
  final bool interactive;
  final bool thin;

  @override
  State<SyncedProgressBar> createState() => _SyncedProgressBarState();
}

class _SyncedProgressBarState extends State<SyncedProgressBar> {
  /// Fixed in every variant, so going thin never shifts the layout.
  static const height = 44.0;

  double? _scrub;

  double _ratioAt(double dx, double width) => width <= 0 ? 0 : (dx / width).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final totalMs = widget.duration.inMilliseconds;

    return Directionality(
      // Playback time runs one way; the bar is never mirrored.
      textDirection: TextDirection.ltr,
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: ChummeSpace.s6),
          child: ValueListenableBuilder<int>(
            valueListenable: widget.position,
            builder: (context, positionMs, _) {
              final current = _scrub == null ? positionMs : (_scrub! * totalMs).round();
              final progress = totalMs <= 0 ? 0.0 : (current / totalMs).clamp(0.0, 1.0);
              final remaining = totalMs <= 0 ? 0 : (totalMs - current) / 1000;
              final label = '${formatClock(current / 1000)} of ${formatClock(totalMs / 1000)}';

              if (widget.thin) {
                return Semantics(
                  label: 'Song position',
                  value: label,
                  child: Align(
                    child: ExcludeSemantics(
                      child: _Track(progress: progress, thickness: 2, track: c.borderSubtle),
                    ),
                  ),
                );
              }

              final canSeek = widget.interactive && totalMs > 0;
              Widget track = LayoutBuilder(
                builder: (context, box) {
                  final bar = _Track(
                    progress: progress,
                    thickness: 4,
                    track: c.borderStrong,
                    thumb: canSeek && progress > 0 && progress < 1,
                  );
                  if (!canSeek) return bar;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) => widget.onSeek(
                      (_ratioAt(d.localPosition.dx, box.maxWidth) * totalMs).round(),
                    ),
                    onHorizontalDragStart: (d) =>
                        setState(() => _scrub = _ratioAt(d.localPosition.dx, box.maxWidth)),
                    onHorizontalDragUpdate: (d) =>
                        setState(() => _scrub = _ratioAt(d.localPosition.dx, box.maxWidth)),
                    onHorizontalDragEnd: (_) {
                      final ratio = _scrub;
                      setState(() => _scrub = null);
                      if (ratio != null) widget.onSeek((ratio * totalMs).round());
                    },
                    onHorizontalDragCancel: () => setState(() => _scrub = null),
                    // The 4dp line is hard to hit; the touch area is taller.
                    child: SizedBox(height: 24, child: Center(child: bar)),
                  );
                },
              );
              // What the value becomes after a five-second step, for the reader
              // to say.
              String after(int ms) =>
                  '${formatClock(ms.clamp(0, totalMs) / 1000)} of ${formatClock(totalMs / 1000)}';
              track = Semantics(
                label: 'Song position',
                value: label,
                hint: canSeek ? null : 'The host controls the position',
                slider: canSeek,
                increasedValue: canSeek ? after(positionMs + 5000) : null,
                decreasedValue: canSeek ? after(positionMs - 5000) : null,
                onIncrease: canSeek
                    ? () => widget.onSeek(math.min(totalMs, positionMs + 5000))
                    : null,
                onDecrease: canSeek ? () => widget.onSeek(math.max(0, positionMs - 5000)) : null,
                child: ExcludeSemantics(child: track),
              );

              final style = t.bodySmall?.copyWith(
                fontSize: ChummeType.caption,
                color: c.textSecondary,
              );
              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  track,
                  const SizedBox(height: 2),
                  ExcludeSemantics(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(formatClock(current / 1000), style: style),
                        Text('-${formatClock(remaining)}', style: style),
                      ],
                    ),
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

class _Track extends StatelessWidget {
  const _Track({
    required this.progress,
    required this.thickness,
    required this.track,
    this.thumb = false,
  });

  final double progress;
  final double thickness;
  final Color track;
  final bool thumb;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    return LayoutBuilder(
      builder: (context, box) => SizedBox(
        height: thickness,
        width: double.infinity,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: box.maxWidth * progress,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.brandPrimary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            if (thumb)
              Positioned(
                left: box.maxWidth * progress - 7,
                top: -5,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(color: c.textPrimary, shape: BoxShape.circle),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
