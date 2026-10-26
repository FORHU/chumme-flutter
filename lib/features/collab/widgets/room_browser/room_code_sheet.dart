import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/music_models.dart';
import '../../data/studio_repository.dart';
import '../artwork.dart';
import '../room_section_label.dart';

/// Asks a guest for a private room's code, six letters or numbers, and joins
/// with it. A wrong code keeps the sheet open and says why beside the field;
/// fixing the code clears it.
class RoomCodeSheet extends StatefulWidget {
  const RoomCodeSheet({super.key, required this.studio, required this.song, required this.join});

  final Studio studio;
  final Track? song;

  /// Null once joined, else the error to show.
  final Future<String?> Function(String code) join;

  @override
  State<RoomCodeSheet> createState() => _RoomCodeSheetState();
}

class _RoomCodeSheetState extends State<RoomCodeSheet> {
  static const _length = 6;

  final _code = TextEditingController();
  String? _error;
  bool _joining = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  bool get _complete => _code.text.length == _length;

  Future<void> _submit() async {
    if (!_complete || _joining) return;
    setState(() {
      _joining = true;
      _error = null;
    });
    final code = _code.text;
    final error = await widget.join(code);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(code);
      return;
    }
    unawaited(HapticFeedback.heavyImpact());
    setState(() {
      _joining = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final studio = widget.studio;
    final song = widget.song;
    final error = _error;
    final singing = studio.activeMembers;

    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color, width: width),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s6),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.textPrimary.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                spacing: 12,
                children: [
                  Artwork(
                    imageUrl: song?.coverUrl,
                    size: 48,
                    radius: 10,
                    fallbackKey: song?.title ?? studio.name,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          studio.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.titleSmall?.copyWith(fontSize: ChummeType.body),
                        ),
                        Text(
                          [?song?.title, '$singing singing'].join(' · '),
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
                ],
              ),
            ),
            const SizedBox(height: ChummeSpace.s5),
            Semantics(
              header: true,
              child: Text(
                'Enter the room code',
                style: t.titleMedium?.copyWith(fontSize: ChummeType.title),
              ),
            ),
            const SizedBox(height: ChummeSpace.s1),
            Text(
              'This room is private. Ask the host for its 6-character code.',
              style: t.bodyMedium?.copyWith(
                color: c.textSecondary,
                fontSize: ChummeType.body,
                height: 1.5,
              ),
            ),
            const SizedBox(height: ChummeSpace.s5),
            const RoomSectionLabel('ROOM CODE'),
            const SizedBox(height: ChummeSpace.s2),
            TextField(
              controller: _code,
              autofocus: true,
              enabled: !_joining,
              textAlign: TextAlign.center,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.go,
              autocorrect: false,
              style: t.headlineSmall?.copyWith(
                fontSize: ChummeType.title,
                fontWeight: FontWeight.w600,
                letterSpacing: 8,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                TextInputFormatter.withFunction(
                  (old, value) => value.copyWith(text: value.text.toUpperCase()),
                ),
                LengthLimitingTextInputFormatter(_length),
              ],
              // Fixing the code clears the error.
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: 'ABC123',
                counterText: '',
                semanticCounterText: '',
                filled: true,
                fillColor: error == null
                    ? c.textPrimary.withValues(alpha: 0.04)
                    : ChummePalette.coral400.withValues(alpha: 0.08),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                enabledBorder: error == null
                    ? border(c.textPrimary.withValues(alpha: 0.12), 1)
                    : border(ChummePalette.coral400, 2),
                focusedBorder: border(error == null ? c.brandPrimary : ChummePalette.coral400, 2),
                disabledBorder: border(c.textPrimary.withValues(alpha: 0.12), 1),
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: ChummeSpace.s2),
                child: Semantics(
                  liveRegion: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          PhosphorIconsBold.warningCircle,
                          size: 16,
                          color: ChummePalette.coral400,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          error,
                          style: t.bodySmall?.copyWith(
                            color: ChummePalette.coral400,
                            fontSize: ChummeType.bodySm,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: ChummeSpace.s5),
            Row(
              spacing: ChummeSpace.s3,
              children: [
                Expanded(
                  child: ChummeButton(
                    label: 'Cancel',
                    size: ChummeButtonSize.lg,
                    variant: ChummeButtonVariant.secondary,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                Expanded(
                  child: ChummeButton(
                    label: 'Join room',
                    size: ChummeButtonSize.lg,
                    loading: _joining,
                    onPressed: _complete ? _submit : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
