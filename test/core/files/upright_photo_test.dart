import 'dart:io';

import 'package:chumme/core/files/device_files.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('upright_photo'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// A landscape JPEG, red on its left half and blue on its right, tagged with
  /// how a phone was held.
  File photo({int? orientation, int width = 400, int height = 200}) {
    final image = img.Image(width: width, height: height);
    for (final p in image) {
      p.x < width / 2 ? p.setRgb(255, 0, 0) : p.setRgb(0, 0, 255);
    }
    if (orientation != null) image.exif.imageIfd.orientation = orientation;
    return File('${dir.path}/photo.jpg')..writeAsBytesSync(img.encodeJpg(image));
  }

  bool isRed(img.Pixel p) => p.r > 200 && p.b < 60;
  bool isBlue(img.Pixel p) => p.b > 200 && p.r < 60;

  test('a portrait shot stored sideways comes out portrait', () async {
    // 6: turn a quarter clockwise to view, as a phone held upright writes.
    final result = await uprightPhoto(photo(orientation: 6));

    expect((result.width, result.height), (200, 400));
    final out = img.decodeJpg(result.jpeg)!;
    expect((out.width, out.height), (200, 400));
    // What was on the left is now on top.
    expect(isRed(out.getPixel(100, 50)), isTrue);
    expect(isBlue(out.getPixel(100, 350)), isTrue);
    // Upright for good: no tag left for anything to miss or apply twice.
    expect(out.exif.imageIfd.hasOrientation && out.exif.imageIfd.orientation != 1, isFalse);
  });

  test('held the other way, or upside down', () async {
    final left = await uprightPhoto(photo(orientation: 8));
    expect((left.width, left.height), (200, 400));
    expect(isBlue(img.decodeJpg(left.jpeg)!.getPixel(100, 50)), isTrue);

    final down = await uprightPhoto(photo(orientation: 3));
    expect((down.width, down.height), (400, 200));
    expect(isBlue(img.decodeJpg(down.jpeg)!.getPixel(50, 100)), isTrue);
  });

  test('an untagged photo keeps its shape', () async {
    final result = await uprightPhoto(photo());
    expect((result.width, result.height), (400, 200));
    expect(isRed(img.decodeJpg(result.jpeg)!.getPixel(50, 100)), isTrue);
  });

  test('a big photo is shrunk without being stretched', () async {
    final turned = await uprightPhoto(photo(orientation: 6), maxSide: 100);
    expect((turned.width, turned.height), (50, 100));
    expect(isRed(img.decodeJpg(turned.jpeg)!.getPixel(25, 12)), isTrue);

    final plain = await uprightPhoto(photo(), maxSide: 100);
    expect((plain.width, plain.height), (100, 50));
  });

  test('a screenshot is measured as it is', () async {
    final png = File('${dir.path}/shot.png')
      ..writeAsBytesSync(img.encodePng(img.Image(width: 108, height: 240)));
    expect(await imageSize(png), (width: 108, height: 240));

    final junk = File('${dir.path}/junk.png')..writeAsBytesSync([1, 2, 3]);
    expect(await imageSize(junk), isNull);
  });

  test('a file that is no image throws', () async {
    final junk = File('${dir.path}/junk.jpg')..writeAsBytesSync([0xFF, 0xD8, 0xFF, 1, 2, 3]);
    await expectLater(uprightPhoto(junk), throwsA(anything));
  });
}
