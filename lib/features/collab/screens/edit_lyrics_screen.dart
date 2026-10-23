import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/lyrics_alignment.dart';
import '../data/music_repository.dart';
import '../widgets/lyrics_editor.dart';

/// Edit Lyrics, for a song you uploaded: its lyrics as stored, timed lines
/// shown with their times ("(0:09) Going back…"), checked as you type like
/// Upload Song. Pops with true once saved. No RN equivalent.
class EditLyricsScreen extends ConsumerStatefulWidget {
  const EditLyricsScreen({super.key, required this.musicId, this.title});

  final String musicId;
  final String? title;

  @override
  ConsumerState<EditLyricsScreen> createState() => _EditLyricsScreenState();
}

class _EditLyricsScreenState extends ConsumerState<EditLyricsScreen> {
  final _lyrics = TextEditingController();
  String? _original;
  double? _duration;
  String? _loadError;
  bool _saving = false;
  String? _failure;

  /// Set once leaving is decided (saved, or changes discarded), so the back
  /// guard lets the pop through.
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _lyrics.dispose();
    super.dispose();
  }

  bool get _loaded => _original != null;
  bool get _dirty => _loaded && _lyrics.text.trim() != _original!.trim();
  bool get _canSave =>
      _dirty && checkLyrics(_lyrics.text, songSeconds: _duration).error == null && !_saving;

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final song = await ref.read(musicRepositoryProvider).lyricsForEditing(widget.musicId);
      if (!mounted) return;
      _lyrics.text = song.lyrics;
      setState(() {
        _original = song.lyrics;
        _duration = song.durationSeconds;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    }
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() {
      _saving = true;
      _failure = null;
    });
    try {
      await ref.read(musicRepositoryProvider).updateLyrics(widget.musicId, _lyrics.text);
      // Timings worked out from the old text no longer fit.
      unawaited(LyricsAligner.forget(widget.musicId));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Lyrics saved')));
      _leave(true);
    } on ApiException catch (e) {
      Log.warn('[EditLyrics] Save failed: $e');
      _fail(e.message);
    } on Object catch (e) {
      Log.warn('[EditLyrics] Save failed: $e');
      _fail('Could not save the lyrics. Please try again.');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _failure = message;
    });
  }

  /// Leaving with unsaved changes asks first.
  Future<void> _close() async {
    if (_saving) return;
    if (!_dirty) {
      context.pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('Your edits to the lyrics will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard', style: TextStyle(color: ChummePalette.coral400)),
          ),
        ],
      ),
    );
    if (discard == true && mounted) _leave();
  }

  /// Pops once the back guard has been rebuilt to allow it.
  void _leave([Object? result]) {
    setState(() => _leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop(result);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    final Widget body;
    if (_loadError != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(ChummeSpace.s6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: ChummeSpace.s4,
            children: [
              Text(_loadError!, textAlign: TextAlign.center, style: t.bodyMedium),
              ChummeButton(
                label: 'Retry',
                variant: ChummeButtonVariant.secondary,
                onPressed: _load,
              ),
            ],
          ),
        ),
      );
    } else if (!_loaded) {
      // The editor's box, at the height of its ten empty lines.
      body = const ChummeSkeleton(
        label: 'Loading lyrics',
        child: Padding(
          padding: EdgeInsets.all(ChummeSpace.s4),
          child: Align(
            alignment: Alignment.topCenter,
            child: ChummeSkeletonBar(height: 240, radius: ChummeRadius.md),
          ),
        ),
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.all(ChummeSpace.s4),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          LyricsEditor(
            controller: _lyrics,
            enabled: !_saving,
            songSeconds: _duration,
            minLines: 10,
            maxLines: null,
            onChanged: (_) => setState(() {}),
          ),
          if (_failure != null) ...[
            const SizedBox(height: ChummeSpace.s4),
            Semantics(
              liveRegion: true,
              child: Row(
                spacing: ChummeSpace.s2,
                children: [
                  const Icon(
                    PhosphorIconsFill.warningCircle,
                    size: 20,
                    color: ChummePalette.coral400,
                  ),
                  Expanded(
                    child: Text(
                      _failure!,
                      style: t.bodyMedium?.copyWith(color: ChummePalette.coral400),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      );
    }

    return PopScope(
      canPop: _leaving || (!_dirty && !_saving),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_leaving) _close();
      },
      child: Scaffold(
        body: ChummeAmbientBackground(
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ChummeSpace.s4,
                    ChummeSpace.s2,
                    ChummeSpace.s4,
                    ChummeSpace.s2,
                  ),
                  child: Row(
                    spacing: ChummeSpace.s2,
                    children: [
                      ChummeIconButton(
                        size: 40,
                        semanticLabel: 'Close lyrics editor',
                        onPressed: _saving ? null : _close,
                        icon: const Icon(PhosphorIconsBold.x),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Edit Lyrics', style: t.titleLarge),
                            if (widget.title case final title? when title.isNotEmpty)
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.bodySmall?.copyWith(color: c.textMuted),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(child: body),
                if (_loaded)
                  Padding(
                    padding: const EdgeInsets.all(ChummeSpace.s4),
                    child: SizedBox(
                      width: double.infinity,
                      child: ChummeButton(
                        label: 'Save Lyrics',
                        size: ChummeButtonSize.lg,
                        loading: _saving,
                        onPressed: _canSave || _saving ? _save : null,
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
