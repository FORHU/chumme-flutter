import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// flutter_test draws text in Ahem, a font of solid boxes, so a golden would
// show neither Poppins nor the Phosphor icons. Load every font the app ships
// (FontManifest.json lists the pubspec's and its packages') before the tests.
// Scoped to this folder: the layout tests in test/ds keep Ahem, which is wider
// than Poppins and so stricter about overflow.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final manifest = json.decode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>;
  for (final family in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in (family['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
  await testMain();
}
