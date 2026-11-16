import 'package:chumme/features/community/data/room_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('VideoNote.fromMessageJson', () {
    test('reads the poster and shape from the socket shape', () {
      final note = VideoNote.fromMessageJson({
        'videoNote': {
          'duration': 12.4,
          'videoUrl': 'https://cdn/v.mp4',
          'posterUrl': 'https://cdn/p.jpg',
          'width': 480,
          'height': 854,
        },
      })!;
      expect(note.duration, 12.4);
      expect(note.posterUrl, 'https://cdn/p.jpg');
      expect(note.aspectRatio, closeTo(480 / 854, 1e-9));
    });

    test('reads them from history metaData', () {
      final note = VideoNote.fromMessageJson({
        'videoMessage': {
          'fileUrl': 'https://cdn/v.mp4',
          'metaData': {
            'duration': 5,
            'posterUrl': 'https://cdn/p.jpg',
            'width': 640,
            'height': 360,
          },
        },
      })!;
      expect(note.videoUrl, 'https://cdn/v.mp4');
      expect(note.posterUrl, 'https://cdn/p.jpg');
      expect(note.aspectRatio, closeTo(16 / 9, 1e-9));
    });

    test('videos sent before posters have neither', () {
      final note = VideoNote.fromMessageJson({
        'videoMessage': {
          'fileUrl': 'https://cdn/v.mp4',
          'metaData': {'duration': 5},
        },
      })!;
      expect(note.posterUrl, isNull);
      expect(note.aspectRatio, isNull);
    });

    test('ignores an empty poster and a zero size', () {
      final note = VideoNote.fromMessageJson({
        'videoNote': {'duration': 5, 'posterUrl': '', 'width': 0, 'height': 360},
      })!;
      expect(note.posterUrl, isNull);
      expect(note.aspectRatio, isNull);
    });
  });
}
