import 'live_demo.dart';
import '../finance/state/wallet.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session.dart';
import 'router.dart';
import 'privacy.dart';
import 'theme/app_theme.dart';

class FinSightApp extends ConsumerWidget {
  const FinSightApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final demo =
        backendMode && ref.watch(sessionProvider).value?['simulation'] == true;
    return MaterialApp.router(
      title: 'FINsight',
      scrollBehavior: const _FinScrollBehavior(),
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      builder: (context, child) => PrivacyCover(
        child: backendMode && phoneDemo
            ? LiveDemo(child: child!)
            : demo
            ? Column(
                children: [
                  Material(
                    color: Theme.of(context).colorScheme.primary,
                    child: SafeArea(
                      bottom: false,
                      child: SizedBox(
                        width: double.infinity,
                        child: Padding(
                          padding: const EdgeInsets.all(5),
                          child: Text(
                            'DEMO  ·  Simulated activity',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: true,
                      child: child!,
                    ),
                  ),
                ],
              )
            : child!,
      ),
      routerConfig: ref.watch(goRouterProvider),
    );
  }
}

class _FinScrollBehavior extends MaterialScrollBehavior {
  const _FinScrollBehavior();

  @override
  ScrollViewKeyboardDismissBehavior getKeyboardDismissBehavior(
    BuildContext context,
  ) => getPlatform(context) == TargetPlatform.iOS
      ? ScrollViewKeyboardDismissBehavior.onDrag
      : super.getKeyboardDismissBehavior(context);
}
