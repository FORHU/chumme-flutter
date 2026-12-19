import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/widgets/posts/posts_feed.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RoomMessage post(String id, String content, {VideoNote? video}) => RoomMessage(
    id: id,
    content: content,
    createdAt: DateTime(2026, 12, 19, 11, 5),
    author: const MessageAuthor(id: 'me', username: 'me'),
    authorId: 'me',
    videoNote: video,
  );

  // A TikTok card without a live player used to throw as it was removed. That
  // cut short Flutter's cleanup of the other cards removed with it, and the
  // next post to arrive turned them into red error boxes.
  testWidgets('a video posted after scrolling past TikTok links breaks no cards', (tester) async {
    final posts = ValueNotifier([
      for (var i = 0; i < 14; i++)
        post('p$i', 'https://www.tiktok.com/@x/photo/7300000000000000000'),
    ]);
    addTearDown(posts.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildChummeTheme(),
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: posts,
              builder: (_, shown, _) => PostsFeed(
                posts: shown,
                currentUserId: 'me',
                onRefresh: () async {},
                onToggleLike: (_) {},
                onOpen: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    for (final offset in [900.0, 2500.0, 900.0, 0.0]) {
      scroll.jumpTo(offset);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }

    // The sending card, then the server's copy in its place.
    const clip = VideoNote(duration: 9, aspectRatio: 9 / 16, processing: true);
    for (final id in ['local-1', 'm1']) {
      posts.value = [...posts.value.take(14), post(id, 'Video Message', video: clip)];
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    }
    expect(find.byType(ErrorWidget), findsNothing);
  });
}
