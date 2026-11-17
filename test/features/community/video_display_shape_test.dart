import 'package:chumme/core/files/device_files.dart';
import 'package:chumme/features/community/widgets/video_controls.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

void main() {
  // A portrait phone clip: stored 1920x1080 with a 90° flag. The Android
  // player reports the upright size plus the turn it applies to the picture.
  const portrait = VideoPlayerValue(
    duration: Duration(seconds: 5),
    size: Size(1080, 1920),
    rotationCorrection: 90,
    isInitialized: true,
  );

  test('a portrait clip stays portrait whatever the rotation correction', () {
    expect(portrait.displaySize, const Size(1080, 1920));
    expect(portrait.displayAspectRatio, 1080 / 1920);
    expect(uprightAspectRatio(portrait), 1080 / 1920);
  });

  test('a landscape clip stays landscape', () {
    const landscape = VideoPlayerValue(
      duration: Duration(seconds: 5),
      size: Size(1920, 1080),
      isInitialized: true,
    );
    expect(landscape.displayAspectRatio, 1920 / 1080);
    expect(uprightAspectRatio(landscape), 1920 / 1080);
  });

  test('no shape before the size is known', () {
    const unknown = VideoPlayerValue(duration: Duration.zero);
    expect(unknown.displayAspectRatio, isNull);
    expect(uprightAspectRatio(unknown), isNull);
  });
}
