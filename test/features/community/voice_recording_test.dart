import 'package:chumme/features/community/providers/voice_recording.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_voice_recorder.dart';

void main() {
  group('buildWaveform', () {
    test('has no samples → a flat 0.3', () {
      expect(buildWaveform(const []), List.filled(20, 0.3));
    });

    test('maps dBFS onto 0.1–1: -60 is the floor, -10 the ceiling', () {
      final bars = buildWaveform([-160, -60, -35, -10, 0], bars: 5);
      expect(bars, [0.1, 0.1, closeTo(0.5, 1e-9), 1.0, 1.0]);
    });

    test('averages each bar’s share of the samples', () {
      // Two bars over four samples: (-60 + -60) / 2 and (-10 + -10) / 2.
      expect(buildWaveform([-60, -60, -10, -10], bars: 2), [0.1, 1.0]);
    });

    test('spreads a short take over every bar instead of leaving the tail loud', () {
      final bars = buildWaveform(List.filled(7, -60.0));
      expect(bars, hasLength(20));
      expect(bars, everyElement(0.1));
    });
  });

  test('duration is whole seconds, never under 1', () {
    expect(voiceDurationSeconds(const Duration(milliseconds: 100)), 1);
    expect(voiceDurationSeconds(const Duration(milliseconds: 1400)), 1);
    expect(voiceDurationSeconds(const Duration(milliseconds: 1500)), 2);
    expect(voiceDurationSeconds(const Duration(seconds: 5)), 5);
  });

  group('VoiceRecording', () {
    late FakeVoiceRecorder recorder;
    late ProviderContainer container;

    VoiceRecordingState state() => container.read(voiceRecordingProvider);
    VoiceRecording notifier() => container.read(voiceRecordingProvider.notifier);

    setUp(() {
      recorder = FakeVoiceRecorder();
      container = ProviderContainer(
        overrides: [voiceRecorderFactoryProvider.overrideWithValue(() => recorder)],
      );
      addTearDown(container.dispose);
      container.listen(voiceRecordingProvider, (_, _) {});
    });

    // `testWidgets` runs on fake time, which the take's timers and clock need.
    testWidgets('records, then finish returns a take with its duration and waveform', (
      tester,
    ) async {
      expect(await notifier().start(onAutoStop: (_) {}), isTrue);
      expect(state().isRecording, isTrue);
      expect(state().remaining, voiceNoteMaxDuration);

      recorder
        ..level(-60)
        ..level(-10);
      await tester.pump(const Duration(milliseconds: 2400));

      final take = await notifier().finish();
      expect(state().isActive, isFalse);
      expect(recorder.log, ['start', 'stop']);
      expect(take, isNotNull);
      expect(take!.path, 'take.m4a');
      expect(take.duration, 2);
      expect(take.waveform, hasLength(20));
      expect(take.waveform.first, 0.1);
      expect(take.waveform.last, 1.0);
    });

    testWidgets('the countdown moves in whole seconds', (tester) async {
      await notifier().start(onAutoStop: (_) {});
      await tester.pump(const Duration(milliseconds: 600));
      expect(state().remaining, voiceNoteMaxDuration, reason: 'still in the first second');

      await tester.pump(const Duration(milliseconds: 600));
      expect(state().remaining, const Duration(seconds: 4));

      await tester.pump(const Duration(milliseconds: 1000));
      expect(state().remaining, const Duration(seconds: 3));
      await notifier().cancel();
    });

    testWidgets('a tap-tap is held open so the recorder has a frame to save', (tester) async {
      await notifier().start(onAutoStop: (_) {});
      await tester.pump(const Duration(milliseconds: 100));

      final pending = notifier().finish();
      await tester.pump(const Duration(milliseconds: 100));
      expect(recorder.log, ['start'], reason: 'still inside the 700 ms minimum');

      await tester.pump(voiceNoteMinDuration);
      final take = await pending;
      expect(recorder.log, ['start', 'stop']);
      expect(take!.duration, 1);
    });

    testWidgets('the time limit stops the take and hands it over', (tester) async {
      final taken = <VoiceTake>[];
      await notifier().start(onAutoStop: taken.add);

      await tester.pump(voiceNoteMaxDuration + const Duration(milliseconds: 300));

      expect(taken, hasLength(1));
      expect(taken.single.duration, 5);
      expect(recorder.log, ['start', 'stop']);
      expect(state().isActive, isFalse);
    });

    testWidgets('a longer limit counts down and stops the take', (tester) async {
      final taken = <VoiceTake>[];
      await notifier().start(onAutoStop: taken.add, maxDuration: const Duration(seconds: 30));
      expect(state().remaining, const Duration(seconds: 30));

      await tester.pump(const Duration(seconds: 23));
      expect(state().remaining, const Duration(seconds: 7));

      await tester.pump(const Duration(seconds: 7) + const Duration(milliseconds: 300));
      expect(taken, hasLength(1));
      expect(taken.single.duration, 30);
      expect(state().isActive, isFalse);
    });

    testWidgets('finish just before the limit does not also auto-stop', (tester) async {
      final taken = <VoiceTake>[];
      await notifier().start(onAutoStop: taken.add);
      await tester.pump(const Duration(milliseconds: 4900));

      final take = await notifier().finish();
      await tester.pump(const Duration(seconds: 2));

      expect(take, isNotNull);
      expect(taken, isEmpty);
      expect(recorder.log, ['start', 'stop']);
    });

    testWidgets('a refused microphone records nothing', (tester) async {
      recorder.allowed = false;
      expect(await notifier().start(onAutoStop: (_) {}), isFalse);
      expect(state().isActive, isFalse);
      expect(recorder.log, ['start']);
      expect(await notifier().finish(), isNull);
    });

    testWidgets('cancel drops the take and the time limit never fires', (tester) async {
      final taken = <VoiceTake>[];
      await notifier().start(onAutoStop: taken.add);
      await tester.pump(const Duration(seconds: 1));

      await notifier().cancel();
      await tester.pump(const Duration(seconds: 10));

      expect(state().isActive, isFalse);
      expect(recorder.log, ['start', 'cancel']);
      expect(taken, isEmpty);
    });

    testWidgets('cancel while idle does nothing', (tester) async {
      await notifier().cancel();
      expect(recorder.log, isEmpty);
    });

    testWidgets('a second start while recording is ignored', (tester) async {
      await notifier().start(onAutoStop: (_) {});
      expect(await notifier().start(onAutoStop: (_) {}), isFalse);
      expect(recorder.log, ['start']);
      await notifier().cancel();
    });

    testWidgets('disposing mid-take cancels it and releases the recorder', (tester) async {
      await notifier().start(onAutoStop: (_) {});
      container.dispose();
      await tester.pump();
      expect(recorder.log, ['start', 'cancel']);
      expect(recorder.disposed, isTrue);
    });
  });
}
