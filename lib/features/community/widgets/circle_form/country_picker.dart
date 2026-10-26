import 'package:flutter/material.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/debouncer.dart';
import '../../../../ds/tokens.dart';
import '../../globe/country_centroids.dart';

/// `PH` → 🇵🇭 (regional indicator letters).
String flagEmoji(String code) =>
    String.fromCharCodes(code.toUpperCase().codeUnits.map((u) => 0x1F1E6 + u - 0x41));

/// Search box over a row of country chips, limited to the countries the globe
/// can place (RN `CountryPicker`).
class CountryPicker extends StatefulWidget {
  const CountryPicker({super.key, required this.selectedCode, required this.onSelect});

  final String? selectedCode;
  final ValueChanged<String> onSelect;

  @override
  State<CountryPicker> createState() => _CountryPickerState();
}

class _CountryPickerState extends State<CountryPicker> {
  String _query = '';
  final _debounce = Debouncer();

  @override
  void dispose() {
    _debounce.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final q = _query.trim().toLowerCase();
    final results = q.isEmpty
        ? supportedCountries
        : supportedCountries
              .where((x) => x.name.toLowerCase().contains(q) || x.code.toLowerCase().startsWith(q))
              .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ChummeSpace.s2,
      children: [
        Text(
          'Where this circle sits on the globe.',
          style: t.bodySmall?.copyWith(color: c.textMuted),
        ),
        TextField(
          autocorrect: false,
          onChanged: (v) => _debounce(() => setState(() => _query = v)),
          decoration: const InputDecoration(hintText: 'Search countries', isDense: true),
        ),
        SizedBox(
          height: 40,
          child: results.isEmpty
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'No match for “${_query.trim()}”',
                    style: t.bodySmall?.copyWith(color: c.textMuted),
                  ),
                )
              : ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final country in results)
                      Padding(
                        padding: const EdgeInsets.only(right: ChummeSpace.s2),
                        child: ChoiceChip(
                          selected: country.code == widget.selectedCode,
                          onSelected: (_) => widget.onSelect(country.code),
                          avatar: Text(flagEmoji(country.code)),
                          label: Text(country.name),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
