import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../data/lyrics_models.dart';
import '../data/music_models.dart';

/// What a lyrics box holds: timed lines, or why they can't be used. Both null
/// for plain lyrics, or none.
typedef LyricsCheck = ({TimedLyrics? timed, String? error});

/// Reads [text] as [parseTimedLyrics] does, and checks the times against the
/// song's [songSeconds] when that's known.
LyricsCheck checkLyrics(String text, {double? songSeconds}) {
  final TimedLyrics? timed;
  try {
    timed = parseTimedLyrics(text);
  } on FormatException catch (e) {
    return (timed: null, error: e.message);
  }
  if (timed != null && songSeconds != null && timed.lastTime > songSeconds + 1) {
    return (
      timed: timed,
      error:
          '${formatSeconds(timed.lastTime)} is after the song ends '
          '(${formatSeconds(songSeconds)}).',
    );
  }
  return (timed: timed, error: null);
}

/// The lyrics box, as Upload Song and Edit Lyrics use it: the field, what was
/// understood of it as you type ([LyricsCheckView]), and how to add times.
class LyricsEditor extends StatelessWidget {
  const LyricsEditor({
    super.key,
    required this.controller,
    this.enabled = true,
    this.songSeconds,
    this.onChanged,
    this.minLines = 6,
    this.maxLines = 10,
  });

  final TextEditingController controller;
  final bool enabled;

  /// The song's length, to catch times past its end. Null if unknown.
  final double? songSeconds;
  final ValueChanged<String>? onChanged;
  final int minLines;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          enabled: enabled,
          minLines: minLines,
          maxLines: maxLines,
          keyboardType: TextInputType.multiline,
          onChanged: onChanged,
          decoration: const InputDecoration(
            hintText:
                'Paste song lyrics here...\n'
                '(0:09) Add a time before a line to sync it',
          ),
        ),
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.trim().isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: ChummeSpace.s3),
                  child: LyricsCheckView(
                    check: checkLyrics(controller.text, songSeconds: songSeconds),
                  ),
                ),
        ),
        const SizedBox(height: ChummeSpace.s3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: ChummeSpace.s2,
          children: [
            Icon(PhosphorIconsRegular.info, size: 20, color: c.brandPrimary),
            Expanded(
              child: Text(
                'Put a time before each line, like "(0:09) Going back to the '
                'corner", and karaoke shows it right when it\'s sung. A time with '
                'nothing after it marks where the singing stops. Without times, '
                'the lines are spread evenly across the song.',
                style: t.bodySmall?.copyWith(color: c.textMuted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Under the lyrics box: whether the times were understood, with the first
/// few lines as karaoke will show them, or why they can't be used.
class LyricsCheckView extends StatelessWidget {
  const LyricsCheckView({super.key, required this.check});

  final LyricsCheck check;

  static const _previewLines = 3;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final timed = check.timed;
    final error = check.error;

    Widget note(IconData icon, Color color, String text) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: ChummeSpace.s2,
      children: [
        Icon(icon, size: 18, color: color),
        Expanded(
          child: Text(text, style: t.bodySmall?.copyWith(color: color)),
        ),
      ],
    );

    if (error != null) {
      return Semantics(
        liveRegion: true,
        child: note(PhosphorIconsFill.warningCircle, ChummePalette.coral400, error),
      );
    }
    if (timed == null) {
      return note(
        PhosphorIconsRegular.clock,
        c.textMuted,
        'No times found, so the lines will be spread evenly across the song.',
      );
    }

    final count = timed.lineCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: ChummeSpace.s2,
      children: [
        note(
          PhosphorIconsFill.checkCircle,
          c.brandPrimary,
          'Synced: $count ${count == 1 ? 'line' : 'lines'}, '
          '${formatSeconds(timed.segments.first.start)} to ${formatSeconds(timed.lastTime)}',
        ),
        for (final s in timed.segments.take(_previewLines))
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: ChummeSpace.s3,
            children: [
              SizedBox(
                width: 40,
                child: Text(
                  formatSeconds(s.start),
                  textAlign: TextAlign.end,
                  style: t.bodySmall?.copyWith(
                    color: c.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  s.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall,
                ),
              ),
            ],
          ),
        if (timed.segments.length > _previewLines)
          Padding(
            padding: const EdgeInsets.only(left: 40 + ChummeSpace.s3),
            child: Text(
              '+ ${timed.segments.length - _previewLines} more',
              style: t.bodySmall?.copyWith(color: c.textMuted),
            ),
          ),
      ],
    );
  }
}
