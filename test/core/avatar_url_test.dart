import 'package:chumme/core/api/avatar_url.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads every avatar shape the API sends', () {
    expect(avatarUrlFrom({'avatar': 'https://cdn.x/a.jpg'}), 'https://cdn.x/a.jpg');
    expect(
      avatarUrlFrom({
        'avatar': {'fileUrl': 'cdn.x/b.jpg'},
      }),
      'https://cdn.x/b.jpg',
    );
    expect(
      avatarUrlFrom({
        'avatar': {'url': 'http://cdn.x/c.jpg'},
      }),
      'http://cdn.x/c.jpg',
    );
    expect(avatarUrlFrom({'avatarUrl': 'cdn.x/d.jpg'}), 'https://cdn.x/d.jpg');
  });

  test('a file id or blank is no URL', () {
    expect(avatarUrlFrom({'avatar': '0b9a7f8e-1c2d-4e3f-8a9b-0c1d2e3f4a5b'}), isNull);
    expect(avatarUrlFrom({'avatar': '  '}), isNull);
    expect(avatarUrlFrom({}), isNull);
  });

  test('AppUser picks up { fileUrl } avatars', () {
    final user = AppUser.fromJson({
      'id': 'me',
      'username': 'mina',
      'avatar': {'id': 'f1', 'fileUrl': 'cdn.x/me.jpg'},
    });
    expect(user.avatarUrl, 'https://cdn.x/me.jpg');
    expect(user.displayName, 'mina', reason: 'no name falls back to the username');
  });
}
