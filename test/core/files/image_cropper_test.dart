import 'dart:ui';

import 'package:chumme/core/files/image_cropper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const landscape = Size(400, 200);

  group('cropSourceRect', () {
    test('unzoomed and centred, it is the middle square', () {
      expect(
        cropSourceRect(landscape, (scale: 1, offset: Offset.zero)),
        const Rect.fromLTWH(100, 0, 200, 200),
      );
    });

    test('zoomed in, it is a smaller square about the same centre', () {
      expect(
        cropSourceRect(landscape, (scale: 2, offset: Offset.zero)),
        const Rect.fromLTWH(150, 50, 100, 100),
      );
    });

    test('an image moved right shows more of its left', () {
      expect(
        cropSourceRect(landscape, (scale: 1, offset: const Offset(0.5, 0))),
        const Rect.fromLTWH(0, 0, 200, 200),
      );
    });
  });

  group('a wide frame', () {
    // Twice as wide as high, on a square image.
    const square = Size(400, 400);

    test('unzoomed and centred, it is the middle band at full width', () {
      expect(
        cropSourceRect(square, (scale: 1, offset: Offset.zero), aspectRatio: 2),
        const Rect.fromLTWH(0, 100, 400, 200),
      );
    });

    test('the image moves up and down only, until zoomed', () {
      // Offsets are in frame widths: the image is one wide and one high, the
      // frame half a width high.
      expect(
        clampCropOffset(square, 1, const Offset(3, 3), aspectRatio: 2),
        const Offset(0, 0.25),
      );
      expect(
        cropSourceRect(square, (scale: 1, offset: const Offset(0, 0.25)), aspectRatio: 2),
        const Rect.fromLTWH(0, 0, 400, 200),
      );
      expect(
        clampCropOffset(square, 2, const Offset(3, 3), aspectRatio: 2),
        const Offset(0.5, 0.75),
      );
    });
  });

  group('clampCropOffset', () {
    test('keeps the image over the whole frame', () {
      // Unzoomed, the image is two frames wide and one high.
      expect(clampCropOffset(landscape, 1, const Offset(3, 3)), const Offset(0.5, 0));
      expect(clampCropOffset(landscape, 1, const Offset(-3, -3)), const Offset(-0.5, 0));
      // Zoomed twice, there's slack both ways.
      expect(clampCropOffset(landscape, 2, const Offset(3, 3)), const Offset(1.5, 0.5));
    });

    test('a clamped framing never reads outside the image', () {
      for (final image in [landscape, const Size(200, 400)]) {
        for (final aspect in [0.5, 1.0, 1.73, 3.0]) {
          for (final scale in [1.0, 1.7, cropMaxScale]) {
            for (final pull in [const Offset(9, 9), const Offset(-9, 9), const Offset(9, -9)]) {
              final offset = clampCropOffset(image, scale, pull, aspectRatio: aspect);
              final src = cropSourceRect(
                image,
                (scale: scale, offset: offset),
                aspectRatio: aspect,
              );
              expect(src.left, greaterThanOrEqualTo(-1e-9));
              expect(src.top, greaterThanOrEqualTo(-1e-9));
              expect(src.right, lessThanOrEqualTo(image.width + 1e-9));
              expect(src.bottom, lessThanOrEqualTo(image.height + 1e-9));
              expect(src.width / src.height, closeTo(aspect, 1e-9));
            }
          }
        }
      }
    });
  });
}
