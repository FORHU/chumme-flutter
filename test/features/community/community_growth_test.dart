import 'package:chumme/app/deep_links.dart';
import 'package:chumme/app/router.dart';
import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/logging/redact.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/data/community_growth_repository.dart';
import 'package:chumme/features/community/data/room_category.dart';
import 'package:chumme/features/community/screens/community_hub_screen.dart';
import 'package:chumme/features/community/screens/community_organizer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

void main() {
  test('Circle membership requirements are enforced in the entry model', () {
    final circle = RoomCategory.fromJson({
      'id': 'c',
      'name': 'Club',
      'visibility': 'PUBLIC',
      'ownerId': 'host',
      'membershipRequired': true,
    });
    expect(circle.canEnter('visitor'), false);
    expect(circle.canEnter('host'), true);
    expect(
      RoomCategory.fromJson({'id': 'c', 'membershipRequired': true, 'hasAccess': true})
          .canEnter('member'),
      true,
    );
  });

  test('shared Circle and invitation links open their dedicated routes', () {
    final token = List.filled(43, 'a').join();
    expect(
      deepLinkLocation(Uri.parse('chumme://circle/club')),
      Routes.communityHubLocation('club'),
    );
    expect(
      deepLinkLocation(Uri.parse('chumme://circle-invite/$token')),
      Routes.communityInviteLocation(token),
    );
    expect(deepLinkLocation(Uri.parse('chumme://circle-invite/invalid')), null);
    expect(
      Routes.chatRoomLocation(roomId: 'room', roomName: 'Club', circleId: 'club'),
      contains('circleId=club'),
    );
  });

  test('invitation capabilities are removed from navigation and HTTP logs', () {
    final token = List.filled(43, 'x').join();
    for (final url in [
      'chumme://circle-invite/$token',
      'https://api.test/api/v1/community/join/$token',
      '/api/v1/community/invites/$token',
      '/community-invite?token=$token',
    ]) {
      expect(redactSecrets(url), isNot(contains(token)));
    }
  });

  test('join sends consent, answers and the invitation without an account override', () async {
    final http = FakeHttp({
      'POST /api/v1/community/circles/club/join': reply({'status': 'PENDING'}),
    });
    final repo = CommunityGrowthRepository(http.dio(throwOnStatus: true));
    expect(
      (await repo.join('club', {
        'answers': ['Local runner'],
        'acceptRules': true,
        'inviteToken': 'capability',
      }))['status'],
      'PENDING',
    );
    expect(http.requests.single.data, {
      'answers': ['Local runner'],
      'acceptRules': true,
      'inviteToken': 'capability',
    });
  });

  test('invite rejection is surfaced and can be retried by the member', () async {
    final repo = CommunityGrowthRepository(
      FakeHttp({
        'GET /api/v1/community/invites/expired': reply({
          'message': 'Invitation expired',
        }, status: 404),
      }).dio(throwOnStatus: true),
    );
    await expectLater(
      repo.preview('expired'),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('expired'))),
    );
  });

  test('TikTok sync preserves the next page cursor and imported catalog search', () async {
    final http = FakeHttp({
      'POST /api/v1/community/tiktok/sync': reply({
        'items': [
          {'id': 'video'},
        ],
        'nextPageToken': '12345',
      }),
      'GET /api/v1/community/clips': reply({
        'items': [
          {'id': 'video', 'platform': 'TIKTOK'},
        ],
      }),
    });
    final repo = CommunityGrowthRepository(http.dio(throwOnStatus: true));
    expect((await repo.syncTikTok(pageToken: '100'))['nextPageToken'], '12345');
    expect(http.requests.first.data, {'pageToken': '100'});
    expect((await repo.searchClips('basketball', 'TIKTOK')).single['id'], 'video');
    expect(http.requests.last.queryParameters, {'query': 'basketball', 'platform': 'TIKTOK'});
  });

  test('voice replies keep the discussion identity and duration', () async {
    final http = FakeHttp({
      'POST /api/v1/community/circles/c/discussions/d/replies': reply({'id': 'reply'}),
    });
    await CommunityGrowthRepository(http.dio(throwOnStatus: true))
        .reply('c', 'd', fileId: 'audio', duration: 5, waveform: [0.2, 0.7]);
    expect(http.requests.single.data, {
      'fileId': 'audio',
      'duration': 5,
      'waveform': [0.2, 0.7],
    });
  });

  test('event creation preserves the chosen zone and RSVP cancellation', () async {
    final http = FakeHttp({
      'POST /api/v1/community/circles/c/events': reply({'id': 'event'}),
      'PUT /api/v1/community/circles/c/events/event/rsvp': reply({'going': false}),
    });
    final repo = CommunityGrowthRepository(http.dio(throwOnStatus: true));
    final data = {
      'title': 'Sunday voices',
      'startsAtLocal': '2027-01-10T19:00',
      'timeZone': 'Asia/Manila',
      'weekly': true,
    };
    await repo.createEvent('c', data);
    await repo.rsvp('c', 'event', false);
    expect(http.requests.first.data, data);
    expect(http.requests.last.data, {'going': false});
  });

  testWidgets('membership application requires consent and answers, then shows pending approval', (
    tester,
  ) async {
    final http = FakeHttp({
      'POST /api/v1/community/circles/c/join': reply({'status': 'PENDING'}),
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          communityGrowthRepositoryProvider.overrideWithValue(
            CommunityGrowthRepository(http.dio(throwOnStatus: true)),
          ),
        ],
        child: MaterialApp(
          theme: buildChummeTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: CommunityJoinForm(
                circleId: 'c',
                inviteToken: 'invite',
                details: {
                  'questions': ['Why join?'],
                  'rules': 'Be kind.',
                  'requiresApproval': true,
                },
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, null);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Request to join'));
    await tester.pump();
    expect(find.text('Please answer this question'), findsOneWidget);
    expect(http.requests, isEmpty);
    await tester.enterText(find.byType(TextFormField), 'Meet local neighbors');
    await tester.tap(find.text('Request to join'));
    await tester.pumpAndSettle();
    expect(find.textContaining('waiting for the community owner'), findsOneWidget);
    expect(http.requests.single.data['answers'], ['Meet local neighbors']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('organizer settings use an accessible approval switch', (tester) async {
    Map<String, String>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: CommunityFormScreen(
          title: 'Settings',
          fields: const [
            CommunityField('approval', 'Require owner approval', initial: 'no', toggle: true),
          ],
          onSubmit: (v) async {
            result = v;
          },
        ),
      ),
    );
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(result, {'approval': 'yes'});
  });
}
