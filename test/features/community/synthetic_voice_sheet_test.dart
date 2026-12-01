import 'package:chumme/core/voice/synthetic_voice_repository.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/providers/voice_playback.dart';
import 'package:chumme/features/community/widgets/synthetic_voice_sheet.dart';
import 'package:chumme/features/community/widgets/voice_message_bubble.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_voice_player.dart';

class _Generator extends SyntheticVoiceRepository {
  _Generator() : super(Dio());
  int calls = 0;
  bool fail = false;

  @override
  Future<List<SyntheticVoice>> voices() async => [
    const SyntheticVoice(name: 'en-US-Neural2-A', languages: ['en-US'], gender: 'MALE'),
  ];

  @override
  Future<GeneratedVoiceComment> generate({
    required String text,
    required String voiceName,
    required String languageCode,
    String? ambienceFileId,
    double ambienceLevel = 0.15,
  }) async {
    calls++;
    if (fail) throw StateError('Unavailable');
    return const GeneratedVoiceComment(
      fileId: 'draft',
      audioUrl: 'https://cdn.test/draft.mp3',
      duration: 2,
      waveform: [0.1, 0.4],
    );
  }
}

void main() {
  late _Generator generator;
  late FakeVoicePlayer player;
  late List<GeneratedVoiceComment> posts;

  setUp(() {
    generator = _Generator();
    player = FakeVoicePlayer();
    posts = [];
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syntheticVoiceRepositoryProvider.overrideWithValue(generator),
          voicePlayerFactoryProvider.overrideWithValue(() => player),
        ],
        child: MaterialApp(
          theme: buildChummeTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showSyntheticVoiceSheet(
                  context,
                  onPost: (comment) async {
                    posts.add(comment);
                    return null;
                  },
                ),
                child: const Text('Create comment'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Create comment'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'What a goal!');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Generate preview'));
    await tester.tap(find.text('Generate preview'));
    await tester.pumpAndSettle();
  }

  testWidgets('generation previews the audio and waits for an explicit post', (tester) async {
    await open(tester);
    expect(generator.calls, 1);
    expect(posts, isEmpty);
    expect(player.log, contains('load https://cdn.test/draft.mp3'));
    await tester.ensureVisible(find.text('Post AI voice comment'));
    await tester.tap(find.text('Post AI voice comment'));
    await tester.pumpAndSettle();
    expect(posts.single.fileId, 'draft');
    expect(player.disposed, isTrue);
  });

  testWidgets('editing the comment invalidates its previous preview', (tester) async {
    await open(tester);
    expect(find.text('Post AI voice comment'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'A different comment');
    await tester.pump();
    expect(find.text('Post AI voice comment'), findsNothing);
    expect(posts, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('generation failure offers a retry without posting', (tester) async {
    generator.fail = true;
    await open(tester);
    expect(find.text('Could not create the preview. Please try again.'), findsOneWidget);
    expect(find.text('Post AI voice comment'), findsNothing);
    expect(posts, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('synthetic audio displays its label in the shared voice bubble', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [voicePlayerFactoryProvider.overrideWithValue(() => player)],
        child: MaterialApp(
          theme: buildChummeTheme(),
          home: const Scaffold(
            body: VoiceMessageBubble(
              messageId: 'ai',
              note: VoiceNote(duration: 2, isSynthetic: true),
              isOwn: false,
            ),
          ),
        ),
      ),
    );
    expect(find.text('AI-generated'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
