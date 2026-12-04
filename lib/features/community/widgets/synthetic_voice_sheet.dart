import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/error_message.dart';
import '../../../core/files/device_files.dart';
import '../../../core/files/file_upload_repository.dart';
import '../../../core/voice/synthetic_voice_repository.dart';
import '../providers/voice_playback.dart';

Future<void> showSyntheticVoiceSheet(
  BuildContext context, {
  required Future<String?> Function(GeneratedVoiceComment comment) onPost,
  int maxSeconds = 7,
  String postLabel = 'Post AI voice comment',
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) =>
      _SyntheticVoiceSheet(onPost: onPost, maxSeconds: maxSeconds, postLabel: postLabel),
);

class _SyntheticVoiceSheet extends ConsumerStatefulWidget {
  const _SyntheticVoiceSheet({
    required this.onPost,
    required this.maxSeconds,
    required this.postLabel,
  });
  final String postLabel;
  final Future<String?> Function(GeneratedVoiceComment comment) onPost;
  final int maxSeconds;

  @override
  ConsumerState<_SyntheticVoiceSheet> createState() => _SyntheticVoiceSheetState();
}

class _SyntheticVoiceSheetState extends ConsumerState<_SyntheticVoiceSheet> {
  final _text = TextEditingController();
  late final VoicePlayer _preview;
  StreamSubscription<void>? _completion;
  bool _playing = false;
  bool _completed = false;
  List<SyntheticVoice>? _voices;
  String? _language;
  SyntheticVoice? _voice;
  File? _ambience;
  String? _ambienceName;
  String? _ambienceFileId;
  double _ambienceLevel = 0.15;
  GeneratedVoiceComment? _comment;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  bool _posting = false;

  @override
  void initState() {
    super.initState();
    _preview = ref.read(voicePlayerFactoryProvider)();
    _completion = _preview.completions.listen((_) {
      if (mounted) {
        setState(() {
          _playing = false;
          _completed = true;
        });
      }
    });
    unawaited(_loadVoices());
  }

  @override
  void dispose() {
    _text.dispose();
    unawaited(_completion?.cancel());
    unawaited(_preview.dispose());
    super.dispose();
  }

  Future<void> _loadVoices() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final voices = await ref.read(syntheticVoiceRepositoryProvider).voices();
      if (!mounted) return;
      if (voices.isEmpty) {
        setState(() => _error = 'No voices are available. Please try again later.');
      } else {
        final languages = voices.expand((voice) => voice.languages).toSet().toList()..sort();
        setState(() {
          _voices = voices;
          _selectLanguage(languages.contains('en-US') ? 'en-US' : languages.first);
        });
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load voices. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _selectLanguage(String language) {
    _language = language;
    final choices = _voices!.where((voice) => voice.languages.contains(language)).toList();
    _voice =
        choices.where((voice) => voice.name.contains('Chirp3-HD')).firstOrNull ?? choices.first;
    _invalidatePreview();
  }

  void _invalidatePreview() {
    _comment = null;
    _playing = false;
    _completed = false;
    unawaited(_preview.pause());
  }

  Future<void> _pickAmbience() async {
    try {
      final picked = (await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'flac', 'webm'],
      )).firstOrNull;
      if (picked == null || !mounted) return;
      final file = await localCopyOf(picked);
      if (await file.length() > 10 * 1024 * 1024) {
        if (mounted) setState(() => _error = 'Choose ambience audio smaller than 10 MB.');
        return;
      }
      if (!mounted) return;
      setState(() {
        _ambience = file;
        _ambienceName = picked.name;
        _ambienceFileId = null;
        _error = null;
        _invalidatePreview();
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open that audio file.');
    }
  }

  String _contentType(String name) => switch (name.split('.').last.toLowerCase()) {
    'wav' => 'audio/wav',
    'm4a' => 'audio/m4a',
    'aac' => 'audio/aac',
    'ogg' => 'audio/ogg',
    'flac' => 'audio/flac',
    'webm' => 'audio/webm',
    _ => 'audio/mpeg',
  };

  Future<void> _generate() async {
    final voice = _voice;
    if (_busy || voice == null || _text.text.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _invalidatePreview();
    });
    try {
      final ambience = _ambience;
      if (ambience != null && _ambienceFileId == null) {
        final uploaded = await ref
            .read(fileUploadRepositoryProvider)
            .upload(
              ambience,
              category: 'recordings',
              contentType: _contentType(_ambienceName!),
              filename: _ambienceName!,
            );
        if (!mounted) return;
        _ambienceFileId = uploaded.id;
      }
      final comment = await ref
          .read(syntheticVoiceRepositoryProvider)
          .generate(
            text: _text.text.trim(),
            voiceName: voice.name,
            languageCode: _language!,
            ambienceFileId: _ambienceFileId,
            ambienceLevel: _ambienceLevel,
          );
      if (!mounted) return;
      await _preview.load(comment.audioUrl);
      if (mounted) setState(() => _comment = comment);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not create the preview. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _playPreview() async {
    try {
      if (_playing) {
        await _preview.pause();
        if (mounted) setState(() => _playing = false);
      } else {
        if (_completed) await _preview.seek(Duration.zero);
        await _preview.play();
        if (mounted) {
          setState(() {
            _playing = true;
            _completed = false;
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not play this preview. Please generate it again.');
      }
    }
  }

  Future<void> _post() async {
    final comment = _comment;
    if (comment == null || _busy || _posting) return;
    setState(() {
      _posting = true;
      _error = null;
    });
    try {
      await _preview.pause();
      final error = await widget.onPost(comment);
      if (!mounted) return;
      if (error == null) {
        Navigator.of(context).pop();
      } else {
        setState(() => _error = error);
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not post this comment. Please try again.');
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final languages = _voices?.expand((voice) => voice.languages).toSet().toList()?..sort();
    final choices = _voices?.where((voice) => voice.languages.contains(_language)).toList() ?? [];
    final disabled = _busy || _posting;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Row(
              children: [
                Expanded(child: Text('AI voice comment', style: type.titleLarge)),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              'Create a voice comment up to ${widget.maxSeconds} seconds. It will be labeled “AI-generated”.',
            ),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_voices != null) ...[
              DropdownButtonFormField<String>(
                initialValue: _language,
                decoration: const InputDecoration(labelText: 'Language'),
                isExpanded: true,
                items: [
                  for (final language in languages!)
                    DropdownMenuItem(value: language, child: Text(language)),
                ],
                onChanged: disabled
                    ? null
                    : (language) => setState(() => _selectLanguage(language!)),
              ),
              DropdownButtonFormField<SyntheticVoice>(
                key: ValueKey(_language),
                initialValue: _voice,
                decoration: const InputDecoration(labelText: 'Voice'),
                isExpanded: true,
                items: [
                  for (final voice in choices)
                    DropdownMenuItem(value: voice, child: Text(voice.label(_language!))),
                ],
                onChanged: disabled
                    ? null
                    : (voice) => setState(() {
                        _voice = voice;
                        _invalidatePreview();
                      }),
              ),
              TextField(
                controller: _text,
                enabled: !disabled,
                minLines: 2,
                maxLines: 4,
                maxLength: widget.maxSeconds <= 7 ? 100 : 400,
                decoration: const InputDecoration(
                  labelText: 'Comment',
                  hintText: 'Write what the voice should say',
                ),
                onChanged: (_) => setState(_invalidatePreview),
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: disabled ? null : _pickAmbience,
                      icon: const Icon(Icons.audiotrack_outlined),
                      label: Text(
                        _ambienceName ?? 'Add background ambience',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (_ambience != null)
                    IconButton(
                      tooltip: 'Remove background ambience',
                      onPressed: disabled
                          ? null
                          : () => setState(() {
                              _ambience = null;
                              _ambienceName = null;
                              _ambienceFileId = null;
                              _invalidatePreview();
                            }),
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
              if (_ambience != null) ...[
                Text(
                  'Ambience volume · ${(_ambienceLevel * 100).round()}%',
                  style: type.labelMedium,
                ),
                Slider(
                  value: _ambienceLevel,
                  max: 0.3,
                  divisions: 30,
                  semanticFormatterCallback: (value) => '${(value * 100).round()} percent',
                  onChanged: disabled
                      ? null
                      : (value) => setState(() {
                          _ambienceLevel = value;
                          _invalidatePreview();
                        }),
                ),
              ],
              FilledButton(
                onPressed: disabled || _text.text.trim().isEmpty ? null : _generate,
                child: Text(_busy ? 'Creating preview…' : 'Generate preview'),
              ),
            ],
            if (_error != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: type.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (!_loading && _voices == null)
              TextButton(onPressed: _loadVoices, child: const Text('Try again')),
            if (_comment != null) ...[
              OutlinedButton.icon(
                onPressed: disabled ? null : _playPreview,
                icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                label: Text(
                  '${_playing ? 'Pause' : 'Listen to'} preview · ${_comment!.duration.ceil()}s · AI-generated',
                ),
              ),
              FilledButton(
                onPressed: disabled ? null : _post,
                child: Text(_posting ? 'Saving…' : widget.postLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
