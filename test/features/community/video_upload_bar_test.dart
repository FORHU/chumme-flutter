import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/features/community/providers/chat_room_controller.dart';
import 'package:chumme/features/community/widgets/video_upload_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mb = 1024 * 1024;
  var cancels = 0;

  Future<void> pump(WidgetTester tester, VideoUpload upload) => tester.pumpWidget(
    MaterialApp(
      theme: buildChummeTheme(),
      home: Scaffold(
        body: VideoUploadBar(upload: upload, onCancel: () => cancels++),
      ),
    ),
  );

  double? barValue(WidgetTester tester) =>
      tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value;

  setUp(() => cancels = 0);

  testWidgets('before the size is known it says so, with no count', (tester) async {
    await pump(tester, const VideoUpload());

    expect(find.text('Preparing video…'), findsOneWidget);
    expect(find.textContaining('MB'), findsNothing);
    expect(barValue(tester), isNull);
  });

  testWidgets('shows the percent and how much has gone up', (tester) async {
    await pump(tester, const VideoUpload(sent: 12 * mb, total: 40 * mb));

    expect(find.text('Uploading video… 30%'), findsOneWidget);
    expect(find.text('12.0 / 40.0 MB'), findsOneWidget);
    expect(barValue(tester), closeTo(0.3, 1e-9));
  });

  testWidgets('says it is finishing once every byte is up', (tester) async {
    await pump(tester, const VideoUpload(sent: 40 * mb, total: 40 * mb));

    expect(find.text('Finishing up…'), findsOneWidget);
    expect(barValue(tester), isNull, reason: 'registering has no byte count');
  });

  testWidgets('warns when nothing moves, and clears once bytes move again', (tester) async {
    await pump(tester, const VideoUpload(sent: 12 * mb, total: 40 * mb));

    await tester.pump(videoUploadStallAfter - const Duration(seconds: 1));
    expect(find.text('Upload stalled. Check your connection.'), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Upload stalled. Check your connection.'), findsOneWidget);

    await pump(tester, const VideoUpload(sent: 13 * mb, total: 40 * mb));
    expect(find.text('Upload stalled. Check your connection.'), findsNothing);
    expect(find.text('Uploading video… 32%'), findsOneWidget);
  });

  testWidgets('cancel is one tap', (tester) async {
    await pump(tester, const VideoUpload(sent: 12 * mb, total: 40 * mb));

    await tester.tap(find.byTooltip('Cancel upload'));
    expect(cancels, 1);
  });
}
