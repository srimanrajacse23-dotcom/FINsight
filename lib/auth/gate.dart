import '../app/routes.dart';
import '../finance/state/wallet.dart';
import "../finance/state/planner.dart";
import "../finance/data/planner_repository.dart";

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/app.dart';
import '../finance/data/work_repository.dart';
import '../finance/state/work.dart';
import '../app/router.dart';
import '../finance/data/remote_repository.dart';
import '../finance/state/finance.dart';
import '../app/theme/app_theme.dart';
import '../shared/widgets/engraved_surface.dart';
import '../shared/widgets/fin_motion.dart';
import '../shared/widgets/dashboard_design.dart';
import '../shared/widgets/finsight_section_card.dart';
import 'session.dart';

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session.value != null) {
      return ProviderScope(
        key: ValueKey(session.value!['id']),
        overrides: [
          if (phoneDemo)
            initialLocationProvider.overrideWithValue(
              AppRoutes.profileTab(switch (session.value?['email']) {
                'merchant@example.com' => 'merchant',
                'business@example.com' => 'business',
                _ => 'personal',
              }, AppRoutes.tabHome),
            ),
          goRouterProvider.overrideWith(buildRouter),
          plannerProvider.overrideWith(
            (ref) => PlannerRepository(ref.watch(apiProvider)),
          ),
          workRepositoryProvider.overrideWith(
            (ref) => WorkRepository(ref.watch(apiProvider)),
          ),
          financeRepositoryProvider.overrideWith(
            (ref) => RemoteRepository(ref.read(apiProvider)),
          ),
          snapshotProvider.overrideWith(
            (ref) => ref.watch(financeRepositoryProvider).snapshot(),
          ),
          transactionCommandsProvider.overrideWith(TransactionCommands.new),
        ],
        child: const FinSightApp(),
      );
    }
    return MaterialApp(
      theme: AppTheme.light,
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Builder(
          builder: (context) {
            final reduced = MediaQuery.disableAnimationsOf(context);
            return TweenAnimationBuilder<double>(
              tween: Tween(begin: reduced ? 1 : 0, end: 1),
              duration: reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 1100),
              curve: Curves.easeOutQuart,
              builder: (_, t, child) =>
                  CustomPaint(painter: Horizon(reduced ? 1 : t), child: child),
              child: SafeArea(
                child: Center(
                  child: session.when(
                    loading: () => const CircularProgressIndicator(),
                    error: (_, _) => FilledButton(
                      onPressed: () => ref.invalidate(sessionProvider),
                      child: const Text('Could not restore session · Retry'),
                    ),
                    data: (_) => const FinReveal(child: _SignIn()),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SignIn extends ConsumerStatefulWidget {
  const _SignIn();
  @override
  ConsumerState<_SignIn> createState() => _SignInState();
}

class _SignInState extends ConsumerState<_SignIn> {
  final confirm = TextEditingController();
  final email = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController();
  bool register = false, busy = false, hidden = true;
  String? error;
  @override
  void dispose() {
    confirm.dispose();
    email.dispose();
    password.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    if (register && password.text != confirm.text) {
      setState(() => error = 'Passwords do not match.');
      return;
    }
    if (!email.text.contains('@') ||
        password.text.length < 12 ||
        password.text.length > 128 ||
        (register && name.text.trim().isEmpty)) {
      setState(
        () => error = 'Enter your details and a password of 12–128 characters.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .login(email.text, password.text, register ? name.text : null);
      // Finalize the browser's dormant autofill fields before the dashboard
      // takes over. Disposable demo credentials should never be saved.
      TextInput.finishAutofillContext(shouldSave: !phoneDemo);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is StateError
              ? e.message
              : 'Could not sign in. Check your details.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(20),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          const DashboardBanner(
            'FINsight',
            'Your financial companion',
            art: Padding(
              padding: EdgeInsets.only(right: 20),
              child: FinMark(size: 54),
            ),
          ),
          FinsightSectionCard(
            title: register ? 'Create your account' : 'Welcome back',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                if (register)
                  const Text(
                    'Start with an empty account. Use a unique password and keep it safe. Email verification and password recovery are unavailable.',
                  ),
                if (register)
                  TextField(
                    controller: name,
                    autofillHints: const [AutofillHints.name],
                    decoration: const InputDecoration(
                      labelText: 'Display name',
                    ),
                    textInputAction: TextInputAction.next,
                  ),
                TextField(
                  controller: email,
                  autofillHints: const [AutofillHints.username],
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Email address',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                ),
                TextField(
                  controller: password,
                  autofillHints: [
                    register
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                  ],
                  decoration: InputDecoration(
                    labelText: 'Password',
                    helperText: '12–128 characters',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: 'Toggle visibility',
                      onPressed: () => setState(() => hidden = !hidden),
                      icon: Icon(
                        hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  obscureText: hidden,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: register
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onSubmitted: register ? null : (_) => submit(),
                ),
                if (register)
                  TextField(
                    controller: confirm,
                    decoration: const InputDecoration(
                      labelText: 'Confirm password',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    onSubmitted: (_) => submit(),
                  ),
                if (error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (busy) const LinearProgressIndicator(),
                FilledButton(
                  onPressed: busy ? null : submit,
                  child: Text(register ? 'Sign up' : 'Log in'),
                ),
                if (const bool.fromEnvironment('CLOSED_BETA'))
                  const Text(
                    'Private beta · Sign up in the Android app or use a demo account.',
                    textAlign: TextAlign.center,
                  )
                else
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => setState(() {
                            register = !register;
                            confirm.clear();
                            password.clear();
                            hidden = true;
                            error = null;
                          }),
                    child: Text(
                      register
                          ? 'Already registered? Log in'
                          : 'Create an account',
                    ),
                  ),
              ],
            ),
          ),
          const Text(
            'Connected mode · Use fictional data only',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              shadows: [Shadow(blurRadius: 6, color: Colors.black)],
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}
