import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../data/music_models.dart';
import '../screens/song_list_screen.dart';
import 'artwork.dart';
import 'room_section_label.dart';

/// The Room Browser's "Start a room" tab: pick the songs, name the room, say
/// who can join, start. Port of RN `CreateRoomForm.tsx`
/// (`CreateRoomFormFields` + `CreateRoomFormButton`) as the browser embeds it.
///
/// Unlike RN, the songs are picked here, before the room exists, so the room
/// is ready to sing the moment it's made. Public is preselected, so only the
/// songs and the name can be missing; the button stays off until both are in,
/// and the line under it says which.
///
/// Not ported: the "Invite link" block. RN fills it with a made-up
/// `chumme://join/crowd/<random>` link (and, for private rooms, a code that
/// isn't the one the room is then created with), so it can't be opened. The
/// real code and link are on the room-ready screen, once the room exists.
///
/// Fills the space it's given: the fields scroll and the button stays at the
/// bottom.
class CreateRoomForm extends StatefulWidget {
  const CreateRoomForm({super.key, required this.onCreate});

  /// Called with the trimmed name once the form is valid. [songs] are in play
  /// order.
  final void Function(String name, {required bool isPrivate, required List<Track> songs}) onCreate;

  static const maxNameLength = 30;

  @override
  State<CreateRoomForm> createState() => _CreateRoomFormState();
}

class _CreateRoomFormState extends State<CreateRoomForm> {
  final _name = TextEditingController();
  bool _private = false;
  List<Track> _songs = const [];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _trimmed => _name.text.trim();
  bool get _valid => _trimmed.isNotEmpty && _songs.isNotEmpty;

  Future<void> _pickSongs() async {
    final picks = await pickSongs(context, _songs);
    if (picks != null && mounted) setState(() => _songs = picks);
  }

  void _create() {
    HapticFeedback.mediumImpact();
    widget.onCreate(_trimmed, isPrivate: _private, songs: _songs);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    final hint = switch ((_songs.isEmpty, _trimmed.isEmpty)) {
      (true, true) => 'Pick a song and name your room to start',
      (true, false) => 'Pick a song to start',
      (false, true) => 'Name your room to start',
      (false, false) => 'You can add more songs from inside the room',
    };

    return Column(
      children: [
        Expanded(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(
              ChummeSpace.s4,
              ChummeSpace.s1,
              ChummeSpace.s4,
              ChummeSpace.s4,
            ),
            children: [
              const RoomSectionLabel('SONGS'),
              const SizedBox(height: ChummeSpace.s2),
              _SongSlot(songs: _songs, onPressed: _pickSongs),
              const SizedBox(height: ChummeSpace.s6),
              const RoomSectionLabel('ROOM NAME'),
              const SizedBox(height: ChummeSpace.s2),
              TextField(
                controller: _name,
                maxLength: CreateRoomForm.maxNameLength,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                // Done creates the room once the form is complete, like the button.
                onSubmitted: (_) {
                  if (_valid) _create();
                },
                decoration: const InputDecoration(
                  hintText: 'Name your room',
                  // The count is shown below, beside the hint.
                  counterText: '',
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: ChummeSpace.s2),
                child: Row(
                  spacing: ChummeSpace.s2,
                  children: [
                    Expanded(
                      child: Text(
                        'Shown in the rooms list',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall?.copyWith(
                          color: c.textMuted,
                          fontSize: ChummeType.bodySm,
                        ),
                      ),
                    ),
                    Text(
                      '${_name.text.length}/${CreateRoomForm.maxNameLength}',
                      style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: ChummeType.bodySm),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: ChummeSpace.s6),
              const RoomSectionLabel('WHO CAN JOIN'),
              const SizedBox(height: ChummeSpace.s4),
              _AccessOption(
                icon: PhosphorIconsBold.globe,
                title: 'Public',
                description: 'Anyone can find and join it',
                selected: !_private,
                onTap: () => setState(() => _private = false),
              ),
              const SizedBox(height: ChummeSpace.s2),
              _AccessOption(
                icon: PhosphorIconsBold.lock,
                title: 'Private',
                description: 'Only people with the code',
                selected: _private,
                onTap: () => setState(() => _private = true),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            ChummeSpace.s4,
            ChummeSpace.s2,
            ChummeSpace.s4,
            ChummeSpace.s4,
          ),
          child: Column(
            spacing: 10,
            children: [
              SizedBox(
                width: double.infinity,
                child: ChummeButton(
                  size: ChummeButtonSize.lg,
                  label: 'Start room',
                  onPressed: _valid ? _create : null,
                ),
              ),
              Semantics(
                liveRegion: true,
                child: Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: ChummeType.bodySm),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The songs so far, or a prompt to pick some. Opens the picker either way.
class _SongSlot extends StatelessWidget {
  const _SongSlot({required this.songs, required this.onPressed});

  final List<Track> songs;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final first = songs.isEmpty ? null : songs.first;
    final more = songs.length - 1;

    final (title, subtitle, action) = first == null
        ? ('Pick songs', 'First pick plays first', 'Choose')
        : (
            first.title,
            [
              if (first.artistLabel.isNotEmpty) first.artistLabel,
              if (more > 0) '+$more up next',
            ].join(' · '),
            'Change',
          );

    return Semantics(
      button: true,
      label: first == null
          ? 'Pick songs'
          : 'Songs: ${first.title}${more > 0 ? ', and $more more' : ''}. Change',
      excludeSemantics: true,
      onTap: onPressed,
      child: Material(
        color: first == null
            ? c.textPrimary.withValues(alpha: 0.03)
            : c.brandPrimary.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: first == null
                ? c.textPrimary.withValues(alpha: 0.12)
                : c.brandPrimary.withValues(alpha: 0.35),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              spacing: 12,
              children: [
                if (first == null)
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: c.brandPrimary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(PhosphorIconsBold.plus, size: 24, color: c.brandPrimary),
                  )
                else
                  Artwork(imageUrl: first.coverUrl, size: 56, radius: 12, fallbackKey: first.title),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.titleSmall?.copyWith(fontSize: ChummeType.body),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodySmall?.copyWith(
                            color: c.textSecondary,
                            fontSize: ChummeType.bodySm,
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(
                    action,
                    style: t.labelLarge?.copyWith(color: c.brandPrimary, fontSize: ChummeType.body),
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

/// One of the Public / Private choices: a full-width radio row.
class _AccessOption extends StatelessWidget {
  const _AccessOption({
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      label: '$title. $description',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected
            ? c.brandPrimary.withValues(alpha: 0.10)
            : c.textPrimary.withValues(alpha: 0.03),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: selected
              ? BorderSide(color: c.brandPrimary, width: 2)
              : BorderSide(color: c.textPrimary.withValues(alpha: 0.12)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            // One pixel less inside the thicker selected border, so the
            // content doesn't shift as the choice moves.
            padding: EdgeInsets.all(selected ? 13 : 14),
            child: Row(
              spacing: 12,
              children: [
                AnimatedContainer(
                  duration: ChummeMotion.state,
                  width: 20,
                  height: 20,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? c.brandPrimary : c.textPrimary.withValues(alpha: 0.4),
                      width: 2,
                    ),
                  ),
                  child: selected
                      ? DecoratedBox(
                          decoration: BoxDecoration(color: c.brandPrimary, shape: BoxShape.circle),
                        )
                      : null,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(title, style: t.titleSmall?.copyWith(fontSize: ChummeType.body)),
                      Text(
                        description,
                        style: t.bodySmall?.copyWith(
                          color: c.textSecondary,
                          fontSize: ChummeType.bodySm,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(icon, size: 20, color: c.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
