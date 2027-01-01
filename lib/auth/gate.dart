import '../app/routes.dart';
import '../app/android_tools.dart';
import 'device_lock.dart';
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
import '../shared/widgets/landscape_card.dart';
import '../finance/domain/profile.dart';
import '../shared/widgets/finsight_section_card.dart';
import 'session.dart';
import 'recovery.dart';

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
              AppRoutes.profileTab(
                session.value?['launch'] as String? ??
                    switch (session.value?['email']) {
                      'merchant@example.com' => 'merchant',
                      'business@example.com' => 'business',
                      _ => 'personal',
                    },
                AppRoutes.tabHome,
              ),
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
        child: androidTools && phoneDemo
            ? DeviceLock(
                owner: ref.read(apiProvider).accountId!,
                child: const FinSightApp(),
              )
            : const FinSightApp(),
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
                  : const Duration(milliseconds: 350),
              curve: Curves.easeOutQuart,
              builder: (_, t, child) =>
                  CustomPaint(painter: Horizon(reduced ? 1 : t), child: child),
              child: SafeArea(
                child: Center(
                  child: session.when(
                    loading: () => const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        if (phoneDemo)
                          Padding(
                            padding: EdgeInsets.all(20),
                            child: Text(
                              'Restoring your session… After inactivity this can take about a minute.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                      ],
                    ),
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
  final confirm = TextEditingController(), otp = TextEditingController();
  bool challenge = false;
  final email = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController();
  bool register = false, busy = false, hidden = true;
  @override
  void initState() {
    super.initState();
    if (phoneDemo) {
      ref.read(apiProvider).ensureReady().catchError((Object _) {});
    }
  }

  String? error;
  @override
  void dispose() {
    confirm.dispose();
    otp.dispose();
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
    if (register &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.text.trim())) {
      setState(() => error = 'Enter an email address with a valid domain.');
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
          .login(
            email.text,
            password.text,
            register ? name.text : null,
            code: challenge ? otp.text.trim() : null,
          );
      TextInput.finishAutofillContext(
        shouldSave:
            !phoneDemo ||
            !email.text.trim().toLowerCase().endsWith('@example.com'),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          if (e is StateError && e.message.contains('authenticator')) {
            challenge = true;
            otp.clear();
          }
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
          LandscapeCard(
            ProfileType.personal,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: .76,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const FinMark(size: 36),
                          const SizedBox(width: 8),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'FINsight',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium
                                    ?.copyWith(
                                      color: Colors.white,
                                      letterSpacing: -1.1,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Your financial companion',
                        style: TextStyle(
                          color: Color(0xffd5f4e4),
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          AnimatedSize(
            alignment: Alignment.topCenter,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            child: FinsightSectionCard(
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
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: password,
                      builder: (context, v, _) {
                        final length = v.text.length;
                        if (length == 0) return const SizedBox.shrink();
                        final label = length > 128
                            ? 'Maximum 128 characters'
                            : length < 12
                            ? 'Add ${12 - length} more characters'
                            : length < 16
                            ? 'Minimum length met · Try a longer phrase'
                            : 'Long passphrase · Use a unique password';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LinearProgressIndicator(
                                value: (length / 16).clamp(0.0, 1.0),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                label,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        );
                      },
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
                  if (challenge && !register)
                    TextField(
                      controller: otp,
                      decoration: const InputDecoration(
                        labelText: 'Authenticator code',
                      ),
                      autofillHints: const [AutofillHints.oneTimeCode],
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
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
                  if (busy) ...[
                    const LinearProgressIndicator(),
                    if (phoneDemo)
                      const Text(
                        'Connecting securely… After inactivity the server can take about a minute to wake up.',
                        textAlign: TextAlign.center,
                      ),
                  ],
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 19),
                    onPressed: busy ? null : submit,
                    label: Text(register ? 'Sign up' : 'Log in'),
                  ),
                  if (phoneDemo && androidTools && !register)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => showDialog<void>(
                              context: context,
                              barrierDismissible: false,
                              builder: (_) => RecoveryDialog(email: email.text),
                            ),
                      child: const Text('Use a recovery code'),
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
                              otp.clear();
                              challenge = false;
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
          ),
          const Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0xe207372f),
                borderRadius: BorderRadius.all(Radius.circular(20)),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Text(
                  'Connected mode · Use fictional data only',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
