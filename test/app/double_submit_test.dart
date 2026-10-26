import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every form submit and slow action starts by ignoring a call that comes
/// while one is already running: a double tap, or Done pressed on the
/// keyboard after the button. The button's own disabled state doesn't cover
/// the keyboard, so the guard sits in the handler.
void main() {
  const handlers = {
    'lib/features/auth/screens/login_screen.dart': '_submit',
    'lib/features/auth/screens/signup_screen.dart': '_register',
    'lib/features/auth/screens/forgot_password_screen.dart': '_sendCode',
    'lib/features/auth/screens/reset_password_screen.dart': '_reset',
    'lib/features/auth/screens/verify_email_screen.dart': '_sendCode',
    'lib/features/auth/screens/verify_otp_screen.dart': '_verify',
    'lib/features/auth/screens/permissions_screen.dart': '_allow',
    'lib/features/profile/widgets/edit_profile_sheet.dart': '_submit',
    'lib/features/collab/screens/room_browser_screen.dart': '_create',
    'lib/features/collab/screens/upload_song_screen.dart': '_upload',
    'lib/features/collab/widgets/playlist_sheets.dart': '_submit',
    'lib/features/collab/providers/karaoke/takes.dart': 'save',
    'lib/features/settings/screens/security_login_screen.dart': '_update',
    'lib/features/settings/widgets/confirm_code_sheet.dart': '_submit',
    'lib/features/moderation/screens/report_screen.dart': '_submit',
    'lib/features/community/widgets/circle_form/create_circle_sheet.dart': '_submit',
    'lib/features/community/widgets/circle_form/create_room_sheet.dart': '_submit',
  };

  for (final MapEntry(key: path, value: name) in handlers.entries) {
    test('$name in ${path.split('/').last} ignores a second call while busy', () {
      final source = File(path).readAsStringSync();
      final start = RegExp('Future<\\w+> ${RegExp.escape(name)}\\([^)]*\\) async \\{')
          .firstMatch(source);
      expect(start, isNotNull, reason: 'handler not found');
      final opening = source.substring(start!.end).split('\n').take(4).join('\n');
      expect(
        opening,
        matches(
          RegExp(
            r'if \([^)]*(busy|Busy|saving|Saving|sending|submitting|creating|Uploading|_busy)[^)]*\) return',
          ),
        ),
        reason: 'start $name with an early return while it is already running',
      );
    });
  }
}
