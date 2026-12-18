import 'package:chumme/features/community/providers/inline_video.dart';
import 'package:chumme/features/community/widgets/viewport_visibility.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('videoAutoplayProvider', () {
    late ProviderContainer container;
    String? chosen() => container.read(videoAutoplayProvider);
    VideoAutoplay autoplay() => container.read(videoAutoplayProvider.notifier);

    setUp(() {
      container = ProviderContainer();
      addTearDown(container.dispose);
      container.listen(videoAutoplayProvider, (_, _) {});
    });

    test('nothing autoplays until a video is mostly on screen', () {
      autoplay().report('a', 0.4);
      expect(chosen(), isNull);

      autoplay().report('a', autoplayVisibleFraction);
      expect(chosen(), 'a');
    });

    test('the most visible video wins', () {
      autoplay()
        ..report('a', 0.7)
        ..report('b', 0.95);
      expect(chosen(), 'b');

      autoplay().report('b', 0.2);
      expect(chosen(), 'a', reason: 'b scrolled away');
    });

    test('two fully visible clips do not swap back and forth', () {
      autoplay()
        ..report('a', 1)
        ..report('b', 1);
      expect(chosen(), 'a');
      autoplay().report('a', 1);
      expect(chosen(), 'a');
    });

    test('a video leaving the screen stops being the one', () {
      autoplay().report('a', 1);
      autoplay().report('a', 0);
      expect(chosen(), isNull);
    });
  });

  testWidgets('ViewportVisibility reports how much of the child is in view', (tester) async {
    final seen = <String, double>{};
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 300,
            child: ListView(
              controller: controller,
              children: [
                for (final id in ['top', 'bottom'])
                  ViewportVisibility(
                    onChanged: (f) => seen[id] = f,
                    child: SizedBox(height: 200, child: Text(id)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(seen['top'], 1.0);
    expect(seen['bottom'], closeTo(0.5, 0.01));

    controller.jumpTo(100);
    await tester.pump();
    expect(seen['top'], closeTo(0.5, 0.01));
    expect(seen['bottom'], 1.0);
  });
}
