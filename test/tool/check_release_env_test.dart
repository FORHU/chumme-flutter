import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_release_env.dart';

void main() {
  test('flags the ElevenLabs key when it has a value', () {
    expect(leakedKeys({'API_BASE_URL': 'https://x', 'ELEVENLABS_API_KEY': 'sk_123'}), [
      'ELEVENLABS_API_KEY',
    ]);
  });

  test('passes a config without it, or with it left blank', () {
    expect(leakedKeys({'API_BASE_URL': 'https://x'}), isEmpty);
    expect(leakedKeys({'ELEVENLABS_API_KEY': ''}), isEmpty);
    expect(leakedKeys({'ELEVENLABS_API_KEY': '  '}), isEmpty);
    expect(leakedKeys({'ELEVENLABS_API_KEY': null}), isEmpty);
  });
}
