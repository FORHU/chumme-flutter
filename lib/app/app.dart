import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ds/chumme_theme.dart';
import 'router.dart';

class ChummeApp extends ConsumerWidget {
  const ChummeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Chumme',
      debugShowCheckedModeBanner: false,
      theme: buildChummeTheme(),
      themeMode: ThemeMode.dark,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
