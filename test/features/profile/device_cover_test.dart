import 'dart:io';

import 'package:chumme/features/profile/data/device_cover.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late DeviceCovers covers;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('covers_test');
    covers = DeviceCovers(() async => root);
  });
  tearDown(() => root.delete(recursive: true));

  Future<File> picked(String name, String content) async =>
      File('${root.path}/$name')..writeAsStringSync(content);

  test('no cover until one is saved', () async {
    expect(await covers.current('me'), isNull);
  });

  test('a save is a copy that outlives the picked file', () async {
    final pick = await picked('pick.jpg', 'first');
    final kept = await covers.save('me', pick, extension: 'jpg');
    await pick.delete();

    expect(kept.path, endsWith('.jpg'));
    expect((await covers.current('me'))?.readAsStringSync(), 'first');
  });

  test('saving again replaces the old cover, under a new name', () async {
    final first = await covers.save('me', await picked('a.jpg', 'first'), extension: 'jpg');
    final second = await covers.save('me', await picked('b.png', 'second'), extension: 'png');

    expect(second.path, isNot(first.path), reason: 'a new path, so no stale cached image');
    expect(first.existsSync(), isFalse);
    expect((await covers.current('me'))?.readAsStringSync(), 'second');
  });

  test('each account has its own', () async {
    await covers.save('me', await picked('a.jpg', 'mine'), extension: 'jpg');
    expect(await covers.current('someone-else'), isNull);
  });
}
