import 'dart:io';

import 'package:chumme/ds/debouncer.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only the last action runs, once the delay has passed', () {
    fakeAsync((time) {
      final runs = <String>[];
      final debounce = Debouncer();
      debounce(() => runs.add('b'));
      time.elapse(const Duration(milliseconds: 200));
      debounce(() => runs.add('bu'));
      time.elapse(const Duration(milliseconds: 200));
      expect(runs, isEmpty, reason: 'still typing');
      time.elapse(searchDebounce);
      expect(runs, ['bu']);
    });
  });

  test('cancel drops the waiting action', () {
    fakeAsync((time) {
      var ran = false;
      Debouncer()
        ..call(() => ran = true)
        ..cancel();
      time.elapse(searchDebounce * 2);
      expect(ran, isFalse);
    });
  });

  test('searches keep no timers of their own', () {
    final own = RegExp(r'Timer\(\s*_?debounce|static const _debounce');
    final found = [
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart') && own.hasMatch(file.readAsStringSync())) file.path,
    ];
    expect(found, isEmpty, reason: 'use Debouncer from lib/ds/debouncer.dart');
  });
}
