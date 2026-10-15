import 'dart:async';

import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Stands in for the native player: records what the widget asks of it and
/// "decodes" every video as 1920x1080 straight away.
class FakeVideoPlatform extends VideoPlayerPlatform {
  FakeVideoPlatform({this.failToCreate = false});

  final bool failToCreate;
  final created = <String>[];
  final disposed = <int>[];
  final looping = <int, bool>{};
  final volume = <int, double>{};
  final playing = <int, bool>{};
  final _events = <int, StreamController<VideoEvent>>{};
  bool? mixWithOthers;
  int _nextId = 1;

  @override
  Future<void> init() async {}

  @override
  Future<void> dispose(int playerId) async => disposed.add(playerId);

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    if (failToCreate) throw StateError('no decoder');
    final id = _nextId++;
    created.add(options.dataSource.uri!);
    final events = StreamController<VideoEvent>();
    _events[id] = events;
    events.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 10),
        size: const Size(1920, 1080),
      ),
    );
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;

  @override
  Future<void> setLooping(int playerId, bool value) async => looping[playerId] = value;

  @override
  Future<void> setVolume(int playerId, double value) async => volume[playerId] = value;

  @override
  Future<void> play(int playerId) async => playing[playerId] = true;

  @override
  Future<void> pause(int playerId) async => playing[playerId] = false;

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> setMixWithOthers(bool value) async => mixWithOthers = value;

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> seekTo(int playerId, Duration position) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
  theme: buildChummeTheme(),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(body: child),
  ),
);

/// Removes the widget and lets the async teardown (cancel timer, release the
/// native player) finish, so the test doesn't end with work still pending.
Future<void> _remove(WidgetTester tester) async {
  await tester.pumpWidget(_host(const SizedBox()));
  await _flushAsync(tester);
}

/// Runs queued async work (the plugin's teardown chain) to completion.
Future<void> _flushAsync(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  await tester.pump();
}

void main() {
  late FakeVideoPlatform platform;

  void install(FakeVideoPlatform p) {
    platform = p;
    VideoPlayerPlatform.instance = p;
  }

  setUp(() => install(FakeVideoPlatform()));

  group('ChummeBackgroundVideo', () {
    testWidgets('plays the url muted and looped, and fades in once ready', (tester) async {
      await tester.pumpWidget(_host(const ChummeBackgroundVideo(url: 'https://cdn.test/a.mp4')));
      await tester.pumpAndSettle();

      expect(platform.created, ['https://cdn.test/a.mp4']);
      expect(platform.looping[1], isTrue);
      expect(platform.volume[1], 0);
      expect(platform.playing[1], isTrue);
      expect(platform.mixWithOthers, isTrue);
      expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, 1);
      await _remove(tester);
    });

    testWidgets('stays empty, without throwing, when the video cannot load', (tester) async {
      install(FakeVideoPlatform(failToCreate: true));
      await tester.pumpWidget(_host(const ChummeBackgroundVideo(url: 'https://cdn.test/a.mp4')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, 0);
    });

    testWidgets('a new url loads the next video and then releases the old one', (tester) async {
      await tester.pumpWidget(_host(const ChummeBackgroundVideo(url: 'https://cdn.test/a.mp4')));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_host(const ChummeBackgroundVideo(url: 'https://cdn.test/b.mp4')));
      await tester.pumpAndSettle();

      await _flushAsync(tester);
      expect(platform.created, ['https://cdn.test/a.mp4', 'https://cdn.test/b.mp4']);
      expect(platform.disposed, [1]);
      expect(platform.playing[2], isTrue);
      await _remove(tester);
    });

    testWidgets('does not play when the user prefers reduced motion', (tester) async {
      await tester.pumpWidget(
        _host(const ChummeBackgroundVideo(url: 'https://cdn.test/a.mp4'), reduceMotion: true),
      );
      await tester.pumpAndSettle();

      expect(platform.playing[1], isNot(true));
      await _remove(tester);
    });

    testWidgets('pauses while another route covers it', (tester) async {
      await tester.pumpWidget(
        _host(
          const TickerMode(
            enabled: false,
            child: ChummeBackgroundVideo(url: 'https://cdn.test/a.mp4'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(platform.playing[1], isNot(true));
      await _remove(tester);
    });

    testWidgets('releases the player when removed, even mid-load', (tester) async {
      await tester.pumpWidget(_host(const ChummeBackgroundVideo(url: 'https://cdn.test/a.mp4')));
      await _remove(tester);

      expect(platform.disposed, [1]);
    });
  });
}
