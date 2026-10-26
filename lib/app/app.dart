import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ds/chumme_theme.dart';
import 'deep_links.dart';
import 'keyboard_dismiss.dart';
import 'network_banner.dart';
import 'router.dart';

class ChummeApp extends ConsumerWidget {
  const ChummeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Listens for shared links from launch on.
    ref.watch(deepLinksProvider);
    return MaterialApp.router(
      title: 'Chumme',
      debugShowCheckedModeBanner: false,
      theme: buildChummeTheme(),
      themeMode: ThemeMode.dark,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => TapOutsideClosesKeyboard(child: NetworkBanner(child: child!)),
    );
  }
}
