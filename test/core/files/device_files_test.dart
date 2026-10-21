import 'dart:typed_data';

import 'package:chumme/core/files/device_files.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sniffImageType', () {
    Uint8List bytes(List<int> b) => Uint8List.fromList(b);

    test('reads the type from the first bytes', () {
      expect(sniffImageType(bytes([0xFF, 0xD8, 0xFF, 0xE0, 0, 0])), 'image/jpeg');
      expect(sniffImageType(bytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])), 'image/png');
      expect(
        sniffImageType(bytes([...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBPVP8 '.codeUnits])),
        'image/webp',
      );
    });

    test('anything else, or too little to tell, is null', () {
      expect(sniffImageType(bytes('GIF89a'.codeUnits)), isNull);
      expect(sniffImageType(bytes([...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WAVE'.codeUnits])), isNull);
      expect(sniffImageType(bytes([0xFF, 0xD8])), isNull);
      expect(sniffImageType(Uint8List(0)), isNull);
    });
  });
}
