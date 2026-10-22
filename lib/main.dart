import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' show MapboxOptions;
import 'package:sentry_flutter/sentry_flutter.dart';

import 'app/app.dart';
import 'app/env.dart';
import 'features/collab/providers/media_controls.dart';
import 'features/collab/providers/player_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Env.assertConfigured();
  if (Env.mapboxToken.isNotEmpty) MapboxOptions.setAccessToken(Env.mapboxToken);

  // Before the first frame: Android can also start the app here, with no
  // screen, when a headset button wakes the music service.
  final mediaControls = await AudioServiceMediaControls.start();
  final app = ProviderScope(
    overrides: [mediaControlsProvider.overrideWithValue(mediaControls)],
    child: const ChummeApp(),
  );

  if (Env.sentryDsn.isEmpty) {
    runApp(app);
    return;
  }

  // Same Sentry project as the RN app; `platform: flutter` tells them apart.
  await SentryFlutter.init(
    (options) {
      options
        ..dsn = Env.sentryDsn
        ..environment = Env.appEnv
        ..tracesSampleRate = Env.appEnv == 'production' ? 0.2 : 1.0;
    },
    appRunner: () {
      Sentry.configureScope((scope) => scope.setTag('platform', 'flutter'));
      runApp(SentryWidget(child: app));
    },
  );
}
