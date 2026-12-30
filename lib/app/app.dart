import 'preferences.dart';
import 'theme/night.dart';
import 'live_demo.dart';
import '../finance/state/wallet.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session.dart';
import 'router.dart';
import 'privacy.dart';
import 'theme/app_theme.dart';

class FinSightApp extends ConsumerStatefulWidget {
  const FinSightApp({super.key});

  @override
  ConsumerState<FinSightApp> createState() => _AppState();
}

class _AppState extends ConsumerState<FinSightApp> {
  var prefs = Preferences();
  Object? owner;
  @override
  void dispose() {
    prefs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final identity = (backendMode
        ? ref.watch(sessionProvider).value
        : null)?['id'];
    if (identity != owner) {
      owner = identity;
      prefs.dispose();
      prefs = Preferences(identity as String?);
    }
    final demo =
        backendMode && ref.watch(sessionProvider).value?['simulation'] == true;
    final router = ref.watch(goRouterProvider);
    return PrefScope(
      settings: prefs,
      child: ListenableBuilder(
        listenable: prefs,
        builder: (_, _) => MaterialApp.router(
          title: 'FINsight',
          scrollBehavior: const _FinScrollBehavior(),
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: nightTheme(AppTheme.light),
          themeMode: prefs.dark ? ThemeMode.dark : ThemeMode.light,
          themeAnimationDuration: Duration.zero,
          builder: (context, child) => PrivacyCover(
            child: backendMode && phoneDemo
                ? LiveDemo(
                    key: ValueKey(identity),
                    simulation: demo,
                    child: child!,
                  )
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
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onPrimary,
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
          routerConfig: router,
        ),
      ),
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
