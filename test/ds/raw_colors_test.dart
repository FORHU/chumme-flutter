import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Feature code takes its colours from `lib/ds/tokens.dart` (ChummePalette,
/// ChummeColors) or the theme, never Material's `Colors` or a `Color(0x…)`
/// literal. A colour the kit lacks is added to the palette, with a name.
void main() {
  test('no raw colours in lib/features', () {
    final raw = RegExp(r'\bColors\.\w+|\bColor\(0x|\bColor\.from');
    final found = [
      for (final file in Directory('lib/features').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          for (final (i, line) in file.readAsLinesSync().indexed)
            if (raw.hasMatch(line)) '${file.path}:${i + 1}: ${line.trim()}',
    ];
    expect(found, isEmpty, reason: 'use a ChummePalette / ChummeColors token');
  });
}
