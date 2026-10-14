import 'package:flutter/widgets.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../data/moderation_models.dart';

/// What the report screen shows for each reason. RN `REPORT_REASONS`.
extension ReportReasonCopy on ReportReason {
  String get label => switch (this) {
    ReportReason.spam => 'Spam or scam',
    ReportReason.harassment => 'Harassment or bullying',
    ReportReason.hate => 'Hate speech',
    ReportReason.nudity => 'Nudity or sexual content',
    ReportReason.violence => 'Violence or dangerous acts',
    ReportReason.selfHarm => 'Self-harm or suicide',
    ReportReason.impersonation => 'Pretending to be someone else',
    ReportReason.other => 'Something else',
  };

  String get description => switch (this) {
    ReportReason.spam => 'Fake links, repeated messages, selling or fraud',
    ReportReason.harassment => 'Insults, threats or targeting someone',
    ReportReason.hate => 'Attacks on race, religion, gender, sexuality or disability',
    ReportReason.nudity => 'Explicit images, messages or solicitation',
    ReportReason.violence => 'Graphic content or encouraging harm to others',
    ReportReason.selfHarm => 'Someone may be at risk',
    ReportReason.impersonation => 'Fake account using another person’s identity',
    ReportReason.other => 'Tell us what’s wrong',
  };

  IconData get icon => switch (this) {
    ReportReason.spam => PhosphorIconsRegular.envelope,
    ReportReason.harassment => PhosphorIconsRegular.smileySad,
    ReportReason.hate => PhosphorIconsRegular.megaphone,
    ReportReason.nudity => PhosphorIconsRegular.eyeSlash,
    ReportReason.violence => PhosphorIconsRegular.warning,
    ReportReason.selfHarm => PhosphorIconsRegular.heartBreak,
    ReportReason.impersonation => PhosphorIconsRegular.userCircle,
    ReportReason.other => PhosphorIconsRegular.dotsThreeCircle,
  };
}

String reportQuestion(ReportTargetType type) => type == ReportTargetType.message
    ? 'Why are you reporting this message?'
    : 'Why are you reporting this account?';
