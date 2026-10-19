import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/files/file_upload_repository.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/music_models.dart';
import '../data/music_repository.dart';
import '../providers/library_providers.dart';

/// An audio file picked from the device, copied to local disk if the picker
/// only gave a `content://` URI.
class PickedAudio {
  const PickedAudio({required this.file, required this.name, required this.size});

  final File file;
  final String name;
  final int size;

  /// RN's extension → MIME map in `uploadMusicWithLyrics`; unknown types go
  /// up as `audio/mpeg`, as there.
  String get contentType => switch (name.split('.').last.toLowerCase()) {
    'm4a' => 'audio/m4a',
    'wav' => 'audio/wav',
    'webm' => 'audio/webm',
    'ogg' => 'audio/ogg',
    'aac' => 'audio/aac',
    'flac' => 'audio/flac',
    _ => 'audio/mpeg',
  };
}

/// The device side of an upload: the file picker and the length probe.
/// Swapped in tests.
class SongUploadDevice {
  const SongUploadDevice();

  static const extensions = ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'flac', 'webm'];

  /// Null when the user backs out. `FileType.custom` rather than `audio`: on
  /// iOS `audio` opens the Music library, which needs its own permission and
  /// can't see downloaded files.
  Future<PickedAudio?> pick() async {
    final picked = (await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
    )).firstOrNull;
    if (picked == null) return null;

    var file = picked.path == null ? null : File(picked.path!);
    if (file == null || !await file.exists()) {
      final dir = await getTemporaryDirectory();
      file = File('${dir.path}/upload_${DateTime.now().millisecondsSinceEpoch}_${picked.name}');
      final sink = file.openWrite();
      await sink.addStream(picked.readAsByteStream());
      await sink.close();
    }
    return PickedAudio(
      file: file,
      name: picked.name,
      size: picked.lengthSync() ?? await file.length(),
    );
  }

  /// The song's length, so lists show it instead of 0:00. Null if the file
  /// can't be read in time; the song still uploads. RN `probeAudioDuration`.
  Future<double?> duration(File file) async {
    final player = AudioPlayer();
    try {
      final d = await player.setFilePath(file.path).timeout(const Duration(seconds: 8));
      return d == null ? null : d.inMilliseconds / 1000;
    } on Object catch (e) {
      Log.warn('[UploadSong] Could not read the length: $e');
      return null;
    } finally {
      unawaited(player.dispose());
    }
  }
}

final songUploadDeviceProvider = Provider((ref) => const SongUploadDevice());

/// "Upload Song": pick an audio file, name it, optionally paste lyrics, and
/// add it to the catalogue. Port of RN `UploadSongScreen.tsx`.
///
/// Adds an Artist field RN doesn't have. The API only links artists by record
/// id, so the name goes into the title as "Artist - Song", which the library
/// splits back out (see [splitArtistTitle]).
class UploadSongScreen extends ConsumerStatefulWidget {
  const UploadSongScreen({super.key});

  @override
  ConsumerState<UploadSongScreen> createState() => _UploadSongScreenState();
}

class _UploadSongScreenState extends ConsumerState<UploadSongScreen> {
  final _title = TextEditingController();
  final _artist = TextEditingController();
  final _lyrics = TextEditingController();
  PickedAudio? _file;
  bool _busy = false;
  String? _status;
  String? _failure;

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    _lyrics.dispose();
    super.dispose();
  }

  bool get _ready => _file != null && _title.text.trim().isNotEmpty && !_busy;

  Future<void> _pick() async {
    final PickedAudio? file;
    try {
      file = await ref.read(songUploadDeviceProvider).pick();
    } on Object catch (e) {
      Log.warn('[UploadSong] Pick failed: $e');
      _snack('Could not open that file');
      return;
    }
    if (file == null || !mounted) return;
    setState(() {
      _file = file;
      _failure = null;
      _status = null;
    });
    // Fill the blanks from the file name, "Artist - Song.mp3" included.
    if (_title.text.trim().isEmpty) {
      final base = cleanUploadTitle(file.name.replaceFirst(RegExp(r'\.[^.]+$'), ''));
      final split = splitArtistTitle(base);
      _title.text = split?.title ?? base;
      if (_artist.text.trim().isEmpty && split != null) _artist.text = split.artist;
    }
  }

  Future<void> _upload() async {
    final file = _file;
    final title = _title.text.trim();
    if (file == null || title.isEmpty || _busy) return;
    final artist = _artist.text.trim();
    final fullTitle = artist.isEmpty ? title : '$artist - $title';

    setState(() {
      _busy = true;
      _failure = null;
      _status = 'Uploading song...';
    });
    try {
      final device = ref.read(songUploadDeviceProvider);
      final duration = await device.duration(file.file);
      final uploaded = await ref
          .read(fileUploadRepositoryProvider)
          .uploadMusic(
            file.file,
            contentType: file.contentType,
            filename:
                '${fullTitle.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}.'
                '${file.name.split('.').last.toLowerCase()}',
          );
      if (mounted) setState(() => _status = 'Saving song...');
      final track = await ref
          .read(musicRepositoryProvider)
          .createMusic(
            musicFileId: uploaded.id,
            title: fullTitle,
            lyrics: _lyrics.text,
            durationSeconds: duration,
          );
      // Every list that shows songs picks it up.
      ref
        ..invalidate(libraryTracksProvider)
        ..invalidate(songListProvider)
        ..invalidate(artistsProvider);
      if (!mounted) return;
      _snack('"${track.title}" uploaded');
      context.pop(track);
    } on ApiException catch (e) {
      Log.warn('[UploadSong] Upload failed: $e');
      _fail(e.message);
    } on Object catch (e) {
      Log.warn('[UploadSong] Upload failed: $e');
      _fail('Upload failed. Please try again.');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = null;
      _failure = message;
    });
  }

  void _snack(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final file = _file;

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: ChummeSpace.s2),
      child: Text(text, style: t.labelMedium?.copyWith(color: c.textSecondary)),
    );

    return Scaffold(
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
                      semanticLabel: 'Close upload',
                      onPressed: _busy ? null : () => context.pop(),
                      icon: const Icon(PhosphorIconsBold.x),
                    ),
                    Expanded(child: Text('Upload Song', style: t.titleLarge)),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(ChummeSpace.s4),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    Semantics(
                      button: true,
                      label: file == null
                          ? 'Choose an audio file'
                          : 'Selected ${file.name}. Choose a different file',
                      excludeSemantics: true,
                      child: Material(
                        color: c.surfaceCard,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: file == null ? c.hairlineLight : c.brandPrimary),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: _busy ? null : _pick,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: ChummeSpace.s6,
                              horizontal: ChummeSpace.s4,
                            ),
                            child: Column(
                              spacing: ChummeSpace.s2,
                              children: file == null
                                  ? [
                                      Icon(
                                        PhosphorIconsRegular.cloudArrowUp,
                                        size: 48,
                                        color: c.textMuted,
                                      ),
                                      Text('Tap to select audio file', style: t.titleSmall),
                                      Text(
                                        'MP3, WAV, M4A supported',
                                        style: t.bodySmall?.copyWith(color: c.textMuted),
                                      ),
                                    ]
                                  : [
                                      Icon(
                                        PhosphorIconsFill.fileAudio,
                                        size: 48,
                                        color: c.brandPrimary,
                                      ),
                                      Text(
                                        file.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: t.titleSmall,
                                      ),
                                      Text(
                                        '${(file.size / (1024 * 1024)).toStringAsFixed(2)} MB',
                                        style: t.bodySmall?.copyWith(color: c.textMuted),
                                      ),
                                      Text(
                                        'Tap to change',
                                        style: t.bodySmall?.copyWith(color: c.brandPrimary),
                                      ),
                                    ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: ChummeSpace.s6),
                    label('Song Title'),
                    TextField(
                      controller: _title,
                      enabled: !_busy,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(hintText: 'Enter song title...'),
                    ),
                    const SizedBox(height: ChummeSpace.s4),
                    label('Artist (optional)'),
                    TextField(
                      controller: _artist,
                      enabled: !_busy,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(hintText: 'Who sings it?'),
                    ),
                    const SizedBox(height: ChummeSpace.s4),
                    label('Lyrics (optional)'),
                    TextField(
                      controller: _lyrics,
                      enabled: !_busy,
                      minLines: 6,
                      maxLines: 10,
                      keyboardType: TextInputType.multiline,
                      decoration: const InputDecoration(
                        hintText: 'Paste song lyrics here...\nEach line will be displayed during playback',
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
                            'Each line of the lyrics scrolls during karaoke playback, '
                            'spread evenly across the song.',
                            style: t.bodySmall?.copyWith(color: c.textMuted),
                          ),
                        ),
                      ],
                    ),
                    if (_status != null || _failure != null) ...[
                      const SizedBox(height: ChummeSpace.s4),
                      Semantics(
                        liveRegion: true,
                        child: Row(
                          spacing: ChummeSpace.s2,
                          children: [
                            if (_busy)
                              const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            else
                              const Icon(
                                PhosphorIconsFill.warningCircle,
                                size: 20,
                                color: ChummePalette.coral400,
                              ),
                            Expanded(
                              child: Text(
                                _failure ?? _status!,
                                style: t.bodyMedium?.copyWith(
                                  color: _failure != null ? ChummePalette.coral400 : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(ChummeSpace.s4),
                child: SizedBox(
                  width: double.infinity,
                  child: ChummeButton(
                    label: 'Upload Song',
                    size: ChummeButtonSize.lg,
                    loading: _busy,
                    onPressed: _ready || _busy ? _upload : null,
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
