import 'package:chumme/features/settings/data/notification_settings.dart';
import 'package:chumme/features/settings/data/privacy_settings.dart';
import 'package:chumme/features/settings/legal/legal_text.dart';
import 'package:chumme/features/settings/legal/markdown_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('legal text', () {
    test('is the published version, without internal notes', () {
      for (final md in [termsMarkdown, privacyPolicyMarkdown]) {
        expect(md, isNot(contains('DRAFT for internal review')));
        expect(md, isNot(contains('Notes for the reviewer')));
        expect(md, isNot(contains('[PLACEHOLDER')));
      }
      expect(termsVersion, '2026-10-14');
      expect(privacyPolicyVersion, '2026-10-14');
    });

    test('parses into headings, bullets and paragraphs', () {
      final blocks = parseMarkdown(
        '# Title\n\n**Last updated:** today\nline two\n\n## 1. Rules\n\n- one\n  - nested\n\n---',
      );
      expect(blocks.length, 6);
      expect(parseMarkdown(termsMarkdown).length, greaterThan(50));
    });
  });

  group('notification settings', () {
    test('saved values win; new keys get defaults; required channels stay on', () {
      final s = NotificationSettings.fromJson({
        'master': false,
        'toggles': {'cat.social.push': false, 'cat.security.email': false, 'junk': 3},
        'frequency': 'digest',
        'quietFrom': '23:30',
        'quietTo': 'nonsense',
      });
      expect(s.master, isFalse);
      expect(s.isOn('cat.social.push'), isFalse);
      expect(s.isOn('cat.security.email'), isTrue, reason: 'required, has no switch');
      expect(s.isOn('cat.marketing.t.offers'), isFalse, reason: 'default');
      expect(s.isOn('ch.push'), isTrue, reason: 'default');
      expect(s.frequency, Frequency.digest);
      expect(s.quietFrom, const TimeOfDay(hour: 23, minute: 30));
      expect(s.quietTo, const TimeOfDay(hour: 7, minute: 0), reason: 'unparseable → default');
      // Round-trips.
      final again = NotificationSettings.fromJson(s.toJson());
      expect(again.toJson(), s.toJson());
    });

    test('summarizes a category and spots no channels', () {
      final d = NotificationSettings.defaults();
      final social = notificationCategories.firstWhere((c) => c.id == 'social');
      expect(d.summarize(social), 'Push');
      var off = d;
      for (final c in DeliveryChannel.values) {
        if (off.isOn(channelKey(c.name))) off = off.toggle(channelKey(c.name));
      }
      expect(off.noChannels, isTrue);
      expect(d.noChannels, isFalse);
    });

    test('quiet hours wrap midnight; equal ends are empty', () {
      const from = TimeOfDay(hour: 22, minute: 0), to = TimeOfDay(hour: 7, minute: 0);
      expect(isWithinQuietHours(from, to, DateTime(2026, 1, 1, 23)), isTrue);
      expect(isWithinQuietHours(from, to, DateTime(2026, 1, 1, 6, 59)), isTrue);
      expect(isWithinQuietHours(from, to, DateTime(2026, 1, 1, 7)), isFalse);
      expect(isWithinQuietHours(from, from, DateTime(2026, 1, 1, 22)), isFalse);
    });
  });

  test('privacy settings ignore values that aren’t options', () {
    final s = PrivacySettings.fromJson({'visibility': 'Private', 'message': 'Martians'});
    expect(s.visibility, 'Private');
    expect(s.message, 'Followers', reason: 'default');
    expect(PrivacySettings.fromJson(s.toJson()).toJson(), s.toJson());
  });
}
