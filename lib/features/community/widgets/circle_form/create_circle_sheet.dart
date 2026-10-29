import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../app/env.dart';
import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/circle_drafts.dart';
import '../../data/circle_location.dart';
import '../../data/room_category.dart';
import '../../globe/country_centroids.dart';
import '../../providers/circle_actions.dart';
import '../circle_access/circle_code_sheets.dart';
import '../circle_access/circle_options.dart';
import 'country_picker.dart';
import 'form_sheet.dart';
import 'location_pin_screen.dart';
import 'pickers.dart';

/// Start a Circle: name, type, who can join, where it sits on the globe
/// (country, plus an optional exact pin from the map or the device), icon,
/// colour and description. A private one shows its new code before closing.
/// Pops with the new Circle so the globe can fly to it. Port of RN
/// `CreateCategoryModal`.
Future<RoomCategory?> showCreateCircleSheet(
  BuildContext context, {
  required Iterable<String> existingNames,
}) => showFormSheet<RoomCategory>(
  context,
  (_) => _CreateCircleForm(existingNames: {for (final n in existingNames) n.toLowerCase()}),
);

class _CreateCircleForm extends ConsumerStatefulWidget {
  const _CreateCircleForm({required this.existingNames});

  /// Lowercased, to refuse duplicates before the server does.
  final Set<String> existingNames;

  @override
  ConsumerState<_CreateCircleForm> createState() => _CreateCircleFormState();
}

class _CreateCircleFormState extends ConsumerState<_CreateCircleForm> {
  final _name = TextEditingController();
  final _note = TextEditingController();
  String? _nameError;
  CircleTrait _trait = CircleTrait.none;
  CircleVisibility _visibility = CircleVisibility.public;
  String? _country;
  LngLat? _pin;
  String _emoji = circleEmojis.first;
  ColorTheme _theme = colorThemes.firstWhere((t) => t.id == defaultColorTheme);
  bool _locating = false;
  String? _locateError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(() {
      setState(() => _nameError = null);
    });
    // As RN: try the device once on open, filling only what's still empty.
    WidgetsBinding.instance.addPostFrameCallback((_) => _locate(quiet: true));
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _locate({bool quiet = false}) async {
    setState(() {
      _locating = true;
      _locateError = null;
    });
    final location = ref.read(circleLocationProvider);
    final result = await location.locate();
    final coords = result.coords;
    final country = coords == null ? null : await location.countryAt(coords.lng, coords.lat);
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (coords != null) {
        _pin = quiet ? (_pin ?? coords) : coords;
        _country = quiet ? (_country ?? country) : country;
      } else if (!quiet) {
        _locateError = locateFailureText(result.failure);
      }
    });
  }

  Future<void> _pinOnMap() async {
    final picked = await pickCircleLocation(context, initial: _pin, country: _country);
    if (picked == null || !mounted) return;
    setState(() => _pin = picked);
    final country = await ref.read(circleLocationProvider).countryAt(picked.lng, picked.lat);
    if (mounted) setState(() => _country = country);
  }

  Future<void> _submit() async {
    if (_busy) return;
    final name = _name.text.trim();
    if (widget.existingNames.contains(name.toLowerCase())) {
      setState(() => _nameError = '"$name" already exists');
      return;
    }
    setState(() => _busy = true);
    final code = _visibility == CircleVisibility.private ? newCircleCode() : null;
    RoomCategory? created;
    final ok = await runCircleAction(
      context,
      () async => created = await ref
          .read(circleActionsProvider)
          .createCircle(
            NewCircle(
              name: name,
              trait: _trait,
              visibility: _visibility,
              code: code,
              emoji: _emoji,
              theme: _theme,
              country: _country!,
              note: _note.text.trim().isEmpty ? null : _note.text.trim(),
              position: _pin,
            ),
          ),
      failedTitle: 'Couldn’t create',
      fallbackMessage: 'Failed to create category. Please try again.',
    );
    if (!mounted) return;
    if (ok && code != null) await showCircleCode(context, created!, code: code);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(created);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final canSubmit = _name.text.trim().isNotEmpty && _country != null;
    final pin = _pin;

    return FormSheetScaffold(
      title: 'Create Category',
      submitLabel: 'Create Category',
      busy: _busy,
      onSubmit: canSubmit ? _submit : null,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FormLabel('Name'),
            TextField(
              controller: _name,
              maxLength: 100,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                hintText: 'e.g. Music Lovers',
                counterText: '',
                errorText: _nameError,
              ),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const FormLabel('Type'),
            SegmentedButton<CircleTrait>(
              // The fill marks the pick; a tick would squeeze the labels.
              showSelectedIcon: false,
              segments: [
                for (final trait in CircleTrait.values)
                  ButtonSegment(value: trait, label: SegmentLabel(trait.label)),
              ],
              selected: {_trait},
              onSelectionChanged: (s) => setState(() => _trait = s.single),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const FormLabel('Who can join'),
            SegmentedButton<CircleVisibility>(
              showSelectedIcon: false,
              segments: [
                for (final v in CircleVisibility.values)
                  ButtonSegment(
                    value: v,
                    label: SegmentLabel(v.label),
                    icon: Icon(visibilityIcon(v)),
                  ),
              ],
              selected: {_visibility},
              onSelectionChanged: (s) => setState(() => _visibility = s.single),
            ),
            Padding(
              padding: const EdgeInsets.only(top: ChummeSpace.s2),
              child: Text(
                _visibility.description,
                style: t.bodySmall?.copyWith(color: c.textMuted),
              ),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FormLabel('Location'),
            CountryPicker(
              selectedCode: _country,
              onSelect: (code) => setState(() {
                // A pin in another country no longer applies.
                if (code != _country) _pin = null;
                _country = code;
              }),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: ChummeSpace.s2),
              child: Row(
                spacing: 6,
                children: [
                  Icon(
                    pin != null ? PhosphorIconsFill.mapPin : PhosphorIconsRegular.mapPin,
                    size: 16,
                    color: pin != null ? c.brandPrimary : c.textMuted,
                  ),
                  Expanded(
                    child: Text(
                      pin != null
                          ? '${pin.lat.toStringAsFixed(4)}, ${pin.lng.toStringAsFixed(4)}'
                          : 'No exact spot — the circle will sit at the country centre',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall?.copyWith(
                        color: pin != null ? c.textPrimary : c.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Row(
              spacing: ChummeSpace.s2,
              children: [
                if (Env.mapboxToken.isNotEmpty)
                  Expanded(
                    child: ChummeButton(
                      label: pin != null ? 'Adjust pin' : 'Pin on map',
                      variant: ChummeButtonVariant.secondary,
                      size: ChummeButtonSize.sm,
                      onPressed: _pinOnMap,
                    ),
                  ),
                Expanded(
                  child: ChummeButton(
                    label: 'Use my location',
                    variant: ChummeButtonVariant.secondary,
                    size: ChummeButtonSize.sm,
                    loading: _locating,
                    onPressed: _locating ? null : _locate,
                  ),
                ),
              ],
            ),
            if (_locateError != null)
              Padding(
                padding: const EdgeInsets.only(top: ChummeSpace.s2),
                child: Text(_locateError!, style: t.bodySmall?.copyWith(color: c.textMuted)),
              ),
          ],
        ),
        CircleEmojiPicker(selected: _emoji, onSelect: (e) => setState(() => _emoji = e)),
        ColorThemePicker(selected: _theme, onSelect: (t) => setState(() => _theme = t)),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FormLabel('Description (optional)'),
            TextField(
              controller: _note,
              maxLength: 500,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: "What's this category about?",
                counterText: '',
              ),
            ),
          ],
        ),
      ],
    );
  }
}
