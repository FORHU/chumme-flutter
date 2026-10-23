import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/files/device_files.dart';
import '../../../core/files/file_upload_repository.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/music_models.dart';
import '../data/music_repository.dart';
import '../providers/library_providers.dart';
import 'artwork.dart';

/// The cap shown by the counter under the description. RN
/// `PLAYLIST_DESCRIPTION_MAX`.
const playlistDescriptionMax = 300;

/// Errors appear on submit, then clear as each field becomes valid; nothing is
/// checked while typing. RN `utils/playlistValidation.ts`.
String? validatePlaylistName(String value) =>
    value.trim().isEmpty ? 'Please enter a playlist name.' : null;

String? validatePlaylistDescription(String value) {
  final text = value.trim();
  if (text.isEmpty) return 'Please add a description before saving.';
  if (text.length > playlistDescriptionMax) {
    return 'Please shorten your description to $playlistDescriptionMax characters or less.';
  }
  return null;
}

/// New playlist, with songs to start it off. Returns it once saved.
/// [initialTracks] pre-ticks songs, e.g. when saving the queue.
Future<Playlist?> showCreatePlaylistSheet(
  BuildContext context, {
  List<Track> initialTracks = const [],
}) => showModalBottomSheet<Playlist>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _PlaylistForm(initialTracks: initialTracks),
);

/// Rename, re-describe, change the cover. Returns true once saved.
Future<bool?> showEditPlaylistSheet(BuildContext context, Playlist playlist) =>
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _PlaylistForm(editing: playlist),
    );

/// Add songs to an existing playlist. Returns true if any were added.
Future<bool?> showAddSongsSheet(
  BuildContext context, {
  required String playlistId,
  required Set<String> existingIds,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _AddSongs(playlistId: playlistId, existingIds: existingIds),
);

class _PlaylistForm extends ConsumerStatefulWidget {
  const _PlaylistForm({this.editing, this.initialTracks = const []});

  final Playlist? editing;
  final List<Track> initialTracks;

  @override
  ConsumerState<_PlaylistForm> createState() => _PlaylistFormState();
}

class _PlaylistFormState extends ConsumerState<_PlaylistForm> {
  late final _name = TextEditingController(text: widget.editing?.name);
  late final _description = TextEditingController(text: widget.editing?.description);
  late final Map<String, Track> _picked = {for (final t in widget.initialTracks) t.id: t};
  String? _nameError;
  String? _descriptionError;
  bool _public = true;
  bool _saving = false;
  String? _failure;

  /// A new cover, picked but not uploaded yet.
  PickedImage? _cover;

  /// The playlist's cover is to come off.
  bool _coverRemoved = false;

  bool get _isEdit => widget.editing != null;
  String? get _savedCoverUrl => _coverRemoved ? null : widget.editing?.coverUrl;
  bool get _hasCover => _cover != null || _savedCoverUrl != null;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    final PickedImage? image;
    try {
      image = await ref.read(imagePickerDeviceProvider).pick();
    } on FormatException catch (e) {
      if (mounted) setState(() => _failure = e.message);
      return;
    } on Object catch (e) {
      Log.warn('[Playlist] Cover pick failed: $e');
      if (mounted) setState(() => _failure = 'Could not open that image.');
      return;
    }
    if (image == null || !mounted) return;
    setState(() {
      _cover = image;
      _coverRemoved = false;
      _failure = null;
    });
  }

  void _removeCover() => setState(() {
    _cover = null;
    _coverRemoved = true;
  });

  /// What to send as `imageUrl`: the new cover's URL once it's uploaded, ''
  /// to take the cover off, or null to leave it.
  Future<String?> _coverUrlToSave() async {
    final cover = _cover;
    if (cover == null) return _coverRemoved ? '' : null;
    final uploaded = await ref
        .read(fileUploadRepositoryProvider)
        .upload(
          cover.file,
          category: 'images',
          contentType: cover.contentType,
          filename: 'playlist_cover.${cover.extension}',
        );
    return uploaded.fileUrl;
  }

  Future<void> _submit() async {
    final nameError = validatePlaylistName(_name.text);
    final descriptionError = validatePlaylistDescription(_description.text);
    setState(() {
      _nameError = nameError;
      _descriptionError = descriptionError;
      _failure = null;
    });
    if (nameError != null || descriptionError != null) return;

    setState(() => _saving = true);
    final repo = ref.read(musicRepositoryProvider);
    final navigator = Navigator.of(context);
    try {
      final imageUrl = await _coverUrlToSave();
      if (_isEdit) {
        final id = widget.editing!.id;
        await repo.updatePlaylist(
          id,
          name: _name.text.trim(),
          description: _description.text.trim(),
          imageUrl: imageUrl,
        );
        ref
          ..invalidate(playlistsProvider)
          ..invalidate(playlistProvider(id));
        navigator.pop(true);
      } else {
        final playlist = await repo.createPlaylist(
          name: _name.text.trim(),
          description: _description.text.trim(),
          isPublic: _public,
          imageUrl: imageUrl,
        );
        // One at a time: the server numbers them in the order they arrive.
        for (final track in _picked.values) {
          await repo.addTrack(playlist.id, track.id);
        }
        ref.invalidate(playlistsProvider);
        navigator.pop(playlist);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failure = e.message;
      });
    } on FileSystemException catch (e) {
      Log.warn('[Playlist] Could not read the cover: $e');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failure = 'Could not read that image. Please choose it again.';
      });
    }
  }

  /// The cover as it will be: the one just picked, the saved one, or a tile.
  Widget _coverPreview(BuildContext context) {
    const size = 88.0;
    final placeholder = Artwork(
      imageUrl: _savedCoverUrl,
      size: size,
      radius: 10,
      fallbackKey: widget.editing?.name ?? '',
      icon: PhosphorIconsRegular.image,
    );
    final cover = _cover;
    if (cover == null) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.file(
        cover.file,
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final library = ref.watch(libraryTracksProvider);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ChummeSpace.s3,
          children: [
            Text(_isEdit ? 'Edit playlist' : 'New playlist', style: t.titleLarge),
            Row(
              spacing: ChummeSpace.s4,
              children: [
                // The buttons beside it say the same to a screen reader.
                ExcludeSemantics(
                  child: GestureDetector(
                    onTap: _saving ? null : _pickCover,
                    child: _coverPreview(context),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: ChummeSpace.s2,
                    children: [
                      Text('Cover', style: t.titleSmall),
                      Text(
                        _hasCover
                            ? 'Shown on the playlist and in your library.'
                            : "Optional. Without one, the first song's cover shows.",
                        style: t.bodySmall?.copyWith(color: c.textMuted),
                      ),
                      Wrap(
                        spacing: ChummeSpace.s2,
                        runSpacing: ChummeSpace.s2,
                        children: [
                          ChummeButton(
                            label: _hasCover ? 'Change cover' : 'Choose image',
                            size: ChummeButtonSize.sm,
                            variant: ChummeButtonVariant.secondary,
                            onPressed: _saving ? null : _pickCover,
                          ),
                          if (_hasCover)
                            ChummeButton(
                              label: 'Remove',
                              size: ChummeButtonSize.sm,
                              variant: ChummeButtonVariant.ghost,
                              onPressed: _saving ? null : _removeCover,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            TextField(
              controller: _name,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (v) {
                if (_nameError != null) setState(() => _nameError = validatePlaylistName(v));
              },
              decoration: InputDecoration(labelText: 'Name', errorText: _nameError),
            ),
            TextField(
              controller: _description,
              minLines: 2,
              maxLines: 4,
              maxLength: playlistDescriptionMax,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (v) {
                if (_descriptionError != null) {
                  setState(() => _descriptionError = validatePlaylistDescription(v));
                }
              },
              decoration: InputDecoration(labelText: 'Description', errorText: _descriptionError),
            ),
            if (!_isEdit) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _public,
                onChanged: (v) => setState(() => _public = v),
                title: const Text('Public'),
                subtitle: Text(
                  'Anyone can find and play it',
                  style: t.bodySmall?.copyWith(color: c.textMuted),
                ),
              ),
              Text(
                _picked.isEmpty ? 'Add songs' : 'Add songs (${_picked.length} selected)',
                style: t.titleSmall,
              ),
              library.when(
                loading: () => const ChummeListSkeleton(
                  label: 'Loading songs',
                  count: 5,
                  leadingSize: 40,
                  leadingRadius: 8,
                ),
                error: (e, _) => Text(
                  e is ApiException ? e.message : 'Could not load songs.',
                  style: t.bodySmall?.copyWith(color: c.textMuted),
                ),
                data: (tracks) => SongPicker(
                  tracks: tracks,
                  selectedIds: _picked.keys.toSet(),
                  onToggle: (track) => setState(() {
                    _picked.containsKey(track.id)
                        ? _picked.remove(track.id)
                        : _picked[track.id] = track;
                  }),
                ),
              ),
            ],
            if (_failure != null)
              Text(_failure!, style: t.bodySmall?.copyWith(color: ChummePalette.coral400)),
            ChummeButton(
              label: _isEdit ? 'Save' : 'Create playlist',
              loading: _saving,
              onPressed: _saving ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _AddSongs extends ConsumerStatefulWidget {
  const _AddSongs({required this.playlistId, required this.existingIds});

  final String playlistId;
  final Set<String> existingIds;

  @override
  ConsumerState<_AddSongs> createState() => _AddSongsState();
}

class _AddSongsState extends ConsumerState<_AddSongs> {
  final Map<String, Track> _picked = {};
  bool _saving = false;
  String? _failure;

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _failure = null;
    });
    final repo = ref.read(musicRepositoryProvider);
    final navigator = Navigator.of(context);
    var added = 0;
    try {
      for (final track in _picked.values) {
        await repo.addTrack(widget.playlistId, track.id);
        added++;
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failure = added == 0 ? e.message : 'Added $added, then: ${e.message}';
      });
    } finally {
      if (added > 0) {
        ref
          ..invalidate(playlistsProvider)
          ..invalidate(playlistProvider(widget.playlistId));
      }
    }
    if (_failure == null && mounted) navigator.pop(added > 0);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final library = ref.watch(libraryTracksProvider);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ChummeSpace.s3,
          children: [
            Text('Add songs', style: t.titleLarge),
            library.when(
              loading: () => const ChummeListSkeleton(
                label: 'Loading songs',
                count: 5,
                leadingSize: 40,
                leadingRadius: 8,
              ),
              error: (e, _) => Text(
                e is ApiException ? e.message : 'Could not load songs.',
                style: t.bodySmall?.copyWith(color: c.textMuted),
              ),
              data: (tracks) => SongPicker(
                tracks: tracks,
                selectedIds: _picked.keys.toSet(),
                disabledIds: widget.existingIds,
                onToggle: (track) => setState(() {
                  _picked.containsKey(track.id)
                      ? _picked.remove(track.id)
                      : _picked[track.id] = track;
                }),
              ),
            ),
            if (_failure != null)
              Text(_failure!, style: t.bodySmall?.copyWith(color: ChummePalette.coral400)),
            ChummeButton(
              label: _picked.isEmpty ? 'Add' : 'Add ${_picked.length}',
              loading: _saving,
              onPressed: _saving || _picked.isEmpty ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

/// A searchable list of songs with a tick on each. [disabledIds] are shown
/// ticked and can't be changed: songs the playlist already has.
class SongPicker extends StatefulWidget {
  const SongPicker({
    super.key,
    required this.tracks,
    required this.selectedIds,
    required this.onToggle,
    this.disabledIds = const {},
  });

  final List<Track> tracks;
  final Set<String> selectedIds;
  final Set<String> disabledIds;
  final ValueChanged<Track> onToggle;

  @override
  State<SongPicker> createState() => _SongPickerState();
}

class _SongPickerState extends State<SongPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final q = _query.trim().toLowerCase();
    final shown = q.isEmpty
        ? widget.tracks
        : widget.tracks
              .where(
                (s) => s.title.toLowerCase().contains(q) || s.artistLabel.toLowerCase().contains(q),
              )
              .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ChummeSpace.s2,
      children: [
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: 'Search songs',
            isDense: true,
            prefixIcon: Icon(PhosphorIconsRegular.magnifyingGlass, size: 18, color: c.textMuted),
          ),
        ),
        SizedBox(
          height: 260,
          child: shown.isEmpty
              ? Center(
                  child: Text('No songs found', style: t.bodySmall?.copyWith(color: c.textMuted)),
                )
              : ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) {
                    final track = shown[i];
                    final locked = widget.disabledIds.contains(track.id);
                    final checked = locked || widget.selectedIds.contains(track.id);
                    return CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: checked,
                      onChanged: locked ? null : (_) => widget.onToggle(track),
                      secondary: Artwork(
                        imageUrl: track.coverUrl,
                        size: 40,
                        radius: 8,
                        fallbackKey: track.title,
                      ),
                      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        locked ? 'Already in playlist' : track.artistLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
