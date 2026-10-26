import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Feature code takes its text sizes from the type scale (`ChummeType`, or a
/// theme text style), never a number. Sizes that are deliberately off the
/// scale are listed here with why.
void main() {
  test('no raw font sizes in lib/features', () {
    const allowed = {
      // The 3-2-1 before a take: a full-screen numeral, far past displayXl.
      'lib/features/collab/widgets/karaoke/countdown_overlay.dart',
    };
    final raw = RegExp(r'fontSize:\s*\d');
    final found = [
      for (final file in Directory('lib/features').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart') && !allowed.contains(file.path.replaceAll(r'\', '/')))
          for (final (i, line) in file.readAsLinesSync().indexed)
            if (raw.hasMatch(line)) '${file.path}:${i + 1}: ${line.trim()}',
    ];
    expect(found, isEmpty, reason: 'use a ChummeType size or a theme text style');
  });
}
