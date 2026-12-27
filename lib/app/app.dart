import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router.dart';
import 'privacy.dart';
import 'theme/app_theme.dart';

class FinSightApp extends ConsumerWidget {
  const FinSightApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'FINsight',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      builder: (context, child) => PrivacyCover(child: child!),
      routerConfig: ref.watch(goRouterProvider),
    );
  }
}
