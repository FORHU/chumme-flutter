import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/push/push_notifications.dart';
import '../ds/chumme_theme.dart';
import 'deep_links.dart';
import 'keyboard_dismiss.dart';
import 'network_banner.dart';
import 'router.dart';
import 'theme_mode_provider.dart';

final _lightTheme = buildChummeTheme(brightness: Brightness.light);
final _darkTheme = buildChummeTheme();

/// Status bar icons for each mode. Only the status bar is set, so the system
/// navigation bar keeps doing what it did. A screen with a photo under the
/// status bar (the Profile cover) sets its own.
const _lightModeBar = SystemUiOverlayStyle(
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
);
const _darkModeBar = SystemUiOverlayStyle(
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
);

class ChummeApp extends ConsumerWidget {
  const ChummeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Listens for shared links from launch on.
    ref.watch(deepLinksProvider);
    // Registers for push and opens tapped alerts.
    ref.watch(pushNotificationsProvider);
    return MaterialApp.router(
      title: 'Chumme',
      debugShowCheckedModeBanner: false,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: Theme.brightnessOf(context) == Brightness.light ? _lightModeBar : _darkModeBar,
        child: TapOutsideClosesKeyboard(child: NetworkBanner(child: child!)),
      ),
    );
  }
}
