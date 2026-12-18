import 'dart:async';

import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/features/community/data/community_repository.dart';
import 'package:chumme/features/community/data/community_socket.dart';
import 'package:chumme/features/community/data/room_message.dart';
import 'package:chumme/features/community/providers/chat_room_controller.dart';
import 'package:chumme/features/community/providers/media_links.dart';
import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_repository.dart';
import 'fake_room_socket.dart';

RoomMessage video(String id, String sig, {double? ratio}) => RoomMessage(
  id: id,
  content: 'Video Message',
  createdAt: DateTime(2026),
  authorId: 'u2',
  videoNote: VideoNote(
    duration: 5,
    videoUrl: 'https://s3/v/$id.mp4?sig=$sig',
    posterUrl: 'https://s3/p/$id.jpg?sig=$sig',
    aspectRatio: ratio,
  ),
);

RoomMessage voice(String id, String sig) => RoomMessage(
  id: id,
  content: 'Voice Message',
  createdAt: DateTime(2026),
  authorId: 'u2',
  voiceNote: VoiceNote(
    duration: 3,
    waveform: const [0.2, 0.8],
    audioUrl: 'https://s3/a/$id.m4a?sig=$sig',
  ),
);

RoomMessage text(String id) =>
    RoomMessage(id: id, content: 'hi', createdAt: DateTime(2026), authorId: 'u2');

void main() {
  const args = (roomId: 'r1', roomName: 'BTS Army');
  const me = AppUser(id: 'me', email: 'me@x.y', username: 'me', name: 'Me');

  late FakeRepository repo;
  late ProviderContainer container;
  var now = DateTime(2026, 11, 19, 9);

  ChatRoomState state() => container.read(chatRoomControllerProvider(args));
  ChatRoomController controller() => container.read(chatRoomControllerProvider(args).notifier);
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  /// Runs [body] with the controller's clock at [now].
  Future<T> at<T>(Future<T> Function() body) => withClock(Clock(() => now), body);

  setUp(() {
    now = DateTime(2026, 11, 19, 9);
    repo = FakeRepository();
    container = ProviderContainer(
      overrides: [
        communityRepositoryProvider.overrideWithValue(repo),
        ensureRoomSocketProvider.overrideWithValue(() async => FakeRoomSocket(connected: true)),
        currentUserProvider.overrideWithValue(me),
      ],
    );
    addTearDown(container.dispose);
  });

  /// Opens the room under the test's clock, so its links are signed "now".
  Future<void> loaded(List<RoomMessage> history) => at(() async {
    // Keep the autoDispose provider alive, like the open screen does.
    container.listen(chatRoomControllerProvider(args), (_, _) {});
    repo.history.complete(history);
    await settle();
    await settle();
  });

  test('fresh links replace the old ones and nothing else changes', () async {
    await loaded([video('v1', 'old', ratio: 9 / 16), text('t1'), voice('a1', 'old')]);
    repo.history = Completer()..complete([video('v1', 'new'), text('t1'), voice('a1', 'new')]);

    await at(() => controller().refreshMediaLinks());

    final [v, t, a] = state().messages;
    expect(v.videoNote!.videoUrl, 'https://s3/v/v1.mp4?sig=new');
    expect(v.videoNote!.posterUrl, 'https://s3/p/v1.jpg?sig=new');
    expect(v.videoNote!.aspectRatio, 9 / 16, reason: 'the shape we knew is kept');
    expect(t.content, 'hi');
    expect(a.voiceNote!.audioUrl, 'https://s3/a/a1.m4a?sig=new');
    expect(a.voiceNote!.waveform, [0.2, 0.8]);
  });

  test('messages that arrived live and are not in the page are left alone', () async {
    await loaded([video('v1', 'old')]);
    repo.history = Completer()..complete(<RoomMessage>[]);

    await at(() => controller().refreshMediaLinks());

    expect(state().messages.single.videoNote!.videoUrl, 'https://s3/v/v1.mp4?sig=old');
  });

  test('coming back refreshes only once the links are close to running out', () async {
    await loaded([video('v1', 'old')]);
    repo.calls.clear();

    now = now.add(const Duration(minutes: 30));
    await at(() async => controller().refreshMediaLinksIfStale());
    expect(repo.calls, isEmpty);

    now = now.add(const Duration(minutes: 25));
    repo.history = Completer()..complete([video('v1', 'new')]);
    await at(() async {
      controller().refreshMediaLinksIfStale();
      await settle();
    });
    expect(repo.calls, ['messages r1']);
    expect(state().messages.single.videoNote!.videoUrl, endsWith('sig=new'));
  });

  test('a dead link refetches, but not straight after links were fetched', () async {
    await loaded([video('v1', 'old')]);
    repo.calls.clear();

    await at(() async {
      container.read(mediaLinkFailuresProvider.notifier).report();
      await settle();
    });
    expect(repo.calls, isEmpty, reason: 'links this new have not run out');

    now = now.add(const Duration(minutes: 61));
    repo.history = Completer()..complete([video('v1', 'new')]);
    await at(() async {
      container.read(mediaLinkFailuresProvider.notifier).report();
      await settle();
    });
    expect(repo.calls, ['messages r1']);
    expect(state().messages.single.videoNote!.videoUrl, endsWith('sig=new'));
  });

  test('a failed refresh keeps the old links and can be tried again', () async {
    await loaded([video('v1', 'old')]);
    repo.history = Completer()
      ..completeError(ApiException(message: 'down', kind: ApiErrorKind.network));

    await at(() => controller().refreshMediaLinks());
    expect(state().messages.single.videoNote!.videoUrl, endsWith('sig=old'));

    repo.history = Completer()..complete([video('v1', 'new')]);
    await at(() => controller().refreshMediaLinks());
    expect(state().messages.single.videoNote!.videoUrl, endsWith('sig=new'));
  });

  test('mediaLinkKey drops the signature', () {
    expect(mediaLinkKey('https://s3/v/a.mp4?X-Amz-Signature=abc'), 'https://s3/v/a.mp4');
    expect(mediaLinkKey('https://s3/v/a.mp4'), 'https://s3/v/a.mp4');
  });
}
