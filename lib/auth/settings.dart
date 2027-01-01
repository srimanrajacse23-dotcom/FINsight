import 'simulation_ui.dart';
import '../features/insights/review_tools.dart';
import 'api_client.dart' show Json;
import '../app/preferences.dart';
import '../features/dashboard/personalise.dart';
import '../finance/domain/profile.dart';
import '../shared/widgets/fin_feedback.dart';

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

import 'download_stub.dart' if (dart.library.js_interop) 'download_web.dart';
import 'guide.dart';
import '../features/insights/household.dart';
import 'android_profile.dart';
import '../features/insights/desk.dart';
import '../features/insights/team.dart';
import 'device_lock.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'session.dart';
import 'recovery.dart';
import 'factor.dart';
import '../app/android_tools.dart';
import '../finance/state/wallet.dart' show phoneDemo;
import '../app/privacy.dart';
import 'erase_dialog.dart';

class AccountSettings extends ConsumerStatefulWidget {
  const AccountSettings({super.key, this.profile = ProfileType.personal});
  final ProfileType profile;
  @override
  ConsumerState<AccountSettings> createState() => _AccountSettingsState();
}

class _AccountSettingsState extends ConsumerState<AccountSettings> {
  final current = TextEditingController(),
      next = TextEditingController(),
      confirm = TextEditingController();
  final name = TextEditingController();
  @override
  void initState() {
    super.initState();
    if (phoneDemo && androidTools) updatePreference();
    name.text = ref.read(sessionProvider).value?['name'] as String? ?? '';
  }

  bool? autoDownload;
  Future<void> updatePreference([bool? enabled]) async {
    final value = await deviceAction('updatePreference', {'enabled': ?enabled});
    if (mounted) setState(() => autoDownload = value);
  }

  late final available = checkBiometrics();
  Future<bool> checkBiometrics() async {
    if (kIsWeb ||
        ![
          TargetPlatform.android,
          TargetPlatform.iOS,
          TargetPlatform.macOS,
        ].contains(defaultTargetPlatform)) {
      return false;
    }
    try {
      return (await LocalAuthentication().getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  late final signIns = ref.read(sessionProvider.notifier).signIns();
  late Future<List<SessionInfo>> sessions = ref
      .read(sessionProvider.notifier)
      .devices();
  bool busy = false;
  @override
  void dispose() {
    for (final c in [current, next, confirm, name]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> run(Future<void> Function() command, String notice) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await command();
      if (!mounted) return;
      setState(() {
        sessions = ref.read(sessionProvider.notifier).devices();
      });
    } catch (e) {
      notice = e is StateError
          ? e.message
          : 'Unable to update settings. Retry.';
    } finally {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(notice)));
      }
    }
  }

  Future<void> trust(String action, String title) async {
    String password = '', label = '', code = '';
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              action == 'endUnknown'
                  ? 'This phone and all trusted sessions will stay signed in. Other sessions will end.'
                  : 'Trust lasts until this session ends. Sign-in still requires your usual checks.',
            ),
            if (action == 'trust')
              TextField(
                maxLength: 48,
                decoration: const InputDecoration(labelText: 'Device name'),
                onChanged: (v) => label = v,
              ),
            TextField(
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Current password'),
              onChanged: (v) => password = v,
            ),
            TextField(
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Authenticator code if enabled',
              ),
              onChanged: (v) => code = v.trim(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (result == true && mounted) {
      await run(() async {
        await ref
            .read(apiProvider)
            .call(
              'auth/trust',
              method: 'POST',
              body: {
                'password': password,
                'action': action,
                'label': label,
                if (code.isNotEmpty) 'code': code,
              },
            );
      }, 'Session settings updated');
    }
  }

  Future<void> export(bool demo) async {
    final yes = await showDialog<bool>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Export financial records?'),
        content: const Text(
          'This downloads an unencrypted JSON file containing accounts, payments, transactions, work entries, budgets, categories, bills and goals across all four profiles. Keep it private.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Download'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true || busy) return;
    setState(() => busy = true);
    try {
      final content = await ref
          .read(sessionProvider.notifier)
          .exportLedger(demo);
      if (mounted) {
        await downloadLedger(jsonEncode(content), demo);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not download the ledger. Retry.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> pin(PrivacyCoverState cover) async {
    String input = '';
    final result = await showDialog<String>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Screen cover PIN'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Six digits for this session only. Reloading resets the cover. Use sign out to protect your account.',
            ),
            TextField(
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              maxLength: 6,
              decoration: const InputDecoration(hintText: 'Enter six digits'),
              keyboardType: TextInputType.number,
              onChanged: (v) => input = v,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          if (cover.hasPin)
            TextButton(
              onPressed: () => Navigator.pop(ctx, ''),
              child: const Text('Remove'),
            ),
          FilledButton(
            onPressed: () {
              if (RegExp(r'^[0-9]{6}$').hasMatch(input)) {
                Navigator.pop(ctx, input);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Enter six digits.')),
                );
              }
            },
            child: const Text('Set PIN'),
          ),
        ],
      ),
    );
    if (mounted && result != null) {
      setState(() => cover.configure(result.isEmpty ? null : result));
    }
  }

  Future<void> group(bool invite) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      String value = '';
      if (invite) {
        final data = await ref
            .read(apiProvider)
            .call('demo/invite', method: 'POST', body: {});
        value = data['code'] as String;
      }
      if (!mounted) return;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(invite ? 'Invite a phone' : 'Join a simulation'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                invite
                    ? 'One use within 10 minutes. A new code cancels the previous one. Each of up to three guests gets a separate fictional ledger. Only share with intended participants.'
                    : 'Joining gives you a separate six-month ledger for simulated payments with this group. Your original records stay separate. The host can end the group. Use fictional details only.',
              ),
              const SizedBox(height: 16),
              if (invite)
                SelectableText(
                  value,
                  style: Theme.of(context).textTheme.titleMedium,
                )
              else
                TextField(
                  autocorrect: false,
                  enableSuggestions: false,
                  maxLength: 20,
                  onChanged: (s) => value = s.trim().toLowerCase(),
                  decoration: const InputDecoration(
                    labelText: 'Single-use code',
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(invite ? 'Done' : 'Cancel'),
            ),
            if (!invite)
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Join'),
              ),
            if (invite && androidTools)
              FilledButton.icon(
                onPressed: () => deviceAction('share', {
                  'content':
                      'FINsight demo invitation · $value · Single use, expires in 10 minutes.',
                }),
                icon: const Icon(Icons.share_outlined),
                label: const Text('Share code'),
              ),
          ],
        ),
      );
      if (!mounted || accepted != true) return;
      if (!RegExp(r'^[a-f0-9]{20}$').hasMatch(value)) {
        throw StateError('Enter the full 20-character code.');
      }
      await ref.read(sessionProvider.notifier).switchDemo(true, {
        'code': value,
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is StateError
                  ? e.message
                  : 'Could not reach the group. Retry shortly.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> toggleDemo(bool active, {bool reset = false}) async {
    final guest = ref.read(sessionProvider).value?['guest'] == true;
    int months = 6;
    String pace = 'Balanced', trend = 'Seasonal';
    final yes = await showDialog<bool>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (ctx) => AlertDialog(
        title: Text(
          reset
              ? "Replace simulated activity?"
              : active
              ? guest
                    ? 'Leave shared simulation?'
                    : 'Clear simulated activity?'
              : 'Generate simulated activity?',
        ),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!active || reset)
              SimulationOptions((m, p, t) {
                months = m;
                pace = p;
                trend = t;
              }),
            Text(
              reset
                  ? 'Replaces all demo edits and ends guest access. Original records stay separate.'
                  : active
                  ? guest
                        ? 'Your original account will return. Fictional activity remains in the group until the host clears it.'
                        : 'All simulated records and guest access will be removed. Original accounts stay unchanged.'
                  : 'All four profiles will show fictional activity until you clear it here. Your original records stay separate. Other open sessions for this account will need to reload. No money moves.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              reset
                  ? 'Reset demo'
                  : active
                  ? guest
                        ? 'Leave group'
                        : 'Clear demo'
                  : 'Generate demo',
            ),
          ),
        ],
      ),
    );
    if (yes != true || !mounted || busy) return;
    setState(() => busy = true);
    try {
      await ref
          .read(sessionProvider.notifier)
          .switchDemo(
            !active || reset,
            active && !reset
                ? null
                : {
                    'months': months,
                    'pace': pace,
                    'trend': trend,
                    'reset': reset,
                  },
          );
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is StateError
                  ? e.message
                  : 'Reload to check the workspace before retrying.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).value;
    final demo = session?['simulation'] == true;

    final account = ref.read(sessionProvider.notifier);
    final privacy = PrivacyCover.of(context);
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Account settings'),
          actions: [
            IconButton(
              tooltip: 'Log out',
              icon: const Icon(Icons.logout_rounded),
              onPressed: busy
                  ? null
                  : () async {
                      final yes = await showDialog<bool>(
                        context: context,
                        animationStyle: finModalMotion(context),
                        builder: (ctx) => AlertDialog(
                          title: const Text('Log out on this device?'),
                          content: const Text(
                            'Your other signed-in devices will stay connected.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Log out'),
                            ),
                          ],
                        ),
                      );
                      if (!mounted || yes != true || busy) return;
                      setState(() => busy = true);
                      try {
                        await account.logout();
                        if (context.mounted) {
                          Navigator.of(context).popUntil((r) => r.isFirst);
                        }
                      } catch (_) {
                        if (context.mounted) {
                          setState(() => busy = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Could not log out. Reconnect and retry.',
                              ),
                            ),
                          );
                        }
                      }
                    },
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    session?['email'] ?? '',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (PrefScope.of(context) != null)
                    ListTile(
                      leading: const Icon(Icons.tune_rounded),
                      title: Text(labelFor(context, 'Personalise')),
                      subtitle: Text(
                        PrefScope.of(context)!.bahasa
                            ? 'Tema, bahasa, pintasan dan peringatan'
                            : 'Theme, language, Home and reminders',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Personalise.open(context, widget.profile),
                    ),
                  if (phoneDemo && androidTools && !demo && session != null)
                    AndroidProfile(session['id']),
                  Guide(demo),
                  if (phoneDemo &&
                      androidTools &&
                      !demo &&
                      autoDownload != null)
                    SwitchListTile(
                      title: const Text('Download updates automatically'),
                      subtitle: const Text(
                        'On Android 10+ this phone can save verified APKs to Downloads on unmetered networks while FINsight is open. You install each update.',
                      ),
                      value: autoDownload!,
                      onChanged: updatePreference,
                    ),
                  if (phoneDemo && widget.profile != ProfileType.merchant)
                    ReviewLink(widget.profile),
                  if (phoneDemo) DeskLink(widget.profile),
                  if (phoneDemo && widget.profile == ProfileType.personal)
                    for (final calendar in [false, true])
                      ListTile(
                        leading: Icon(
                          calendar ? Icons.event_note : Icons.groups_outlined,
                        ),
                        title: Text(
                          calendar ? 'Bills & reviews' : 'Family budget',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => HouseholdPage(calendar: calendar),
                          ),
                        ),
                      ),
                  if (phoneDemo && widget.profile != ProfileType.personal)
                    TeamLink(widget.profile),
                  if (DeviceLock.of(context) case final lock?)
                    SwitchListTile(
                      title: const Text('Require device unlock'),
                      subtitle: const Text(
                        'Use your Android screen lock or biometrics when returning to FINsight. Applies to this account on this device.',
                      ),
                      value: lock.enabled,
                      onChanged: (value) async {
                        final ok = await lock.configure(value);
                        if (!mounted) return;
                        setState(() {});
                        if (!ok && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Could not change device lock. Check Android security settings.',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  if (canDownload)
                    TextButton.icon(
                      onPressed: busy ? null : () => export(demo),
                      icon: const Icon(Icons.download),
                      label: const Text('Export ledger'),
                    ),
                  const SizedBox(height: 18),
                  if (demo)
                    const Text(
                      'This workspace contains fictional records. Account changes are unavailable during the simulation.',
                    )
                  else ...[
                    TextField(
                      controller: name,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'Display name',
                      ),
                    ),
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () => run(
                              () => account.rename(name.text.trim()),
                              'Name updated',
                            ),
                      child: const Text('Save name'),
                    ),
                    const SizedBox(height: 16),
                    if (privacy != null) ...[
                      SwitchListTile(
                        title: const Text('Cover after five idle minutes'),
                        value: privacy.idle,
                        onChanged: (v) =>
                            setState(() => privacy.preferences(inactivity: v)),
                      ),
                      ListTile(
                        title: Text(
                          privacy.hasPin ? 'Change cover PIN' : 'Set cover PIN',
                        ),
                        onTap: () => pin(privacy),
                      ),

                      if (privacy.hasPin)
                        FutureBuilder<bool>(
                          future: available,
                          builder: (_, s) => s.data == true
                              ? SwitchListTile(
                                  value: privacy.biometric,
                                  title: const Text('Allow biometric reveal'),
                                  subtitle: const Text(
                                    'Use enrolled device biometrics or your session PIN.',
                                  ),
                                  onChanged: (v) =>
                                      setState(() => privacy.biometric = v),
                                )
                              : const SizedBox.shrink(),
                        ),
                      SwitchListTile(
                        title: const Text('Cover when in background'),
                        subtitle: const Text(
                          'For this session only. Set a PIN above to require it on reveal.',
                        ),
                        value: privacy.automatic,
                        onChanged: (v) =>
                            setState(() => privacy.preferences(auto: v)),
                      ),
                      SwitchListTile(
                        title: const Text('Reduce motion'),
                        value: privacy.reduceMotion,
                        onChanged: (v) =>
                            setState(() => privacy.preferences(reduce: v)),
                      ),
                      OutlinedButton.icon(
                        onPressed: privacy.cover,
                        icon: const Icon(Icons.visibility_off_outlined),
                        label: const Text('Cover screen now'),
                      ),
                    ],
                    if (phoneDemo && androidTools && !demo)
                      ListTile(
                        leading: const Icon(Icons.key_outlined),
                        title: const Text('One-time recovery code'),
                        subtitle: const Text(
                          'Prepare for a forgotten password',
                        ),
                        onTap: () => showDialog<void>(
                          context: context,
                          barrierDismissible: false,
                          builder: (_) => const RecoveryDialog(),
                        ),
                      ),
                    if (phoneDemo && androidTools && !demo)
                      for (final change in [false, true])
                        ListTile(
                          leading: Icon(
                            change
                                ? Icons.alternate_email
                                : Icons.security_outlined,
                          ),
                          title: Text(
                            change ? 'Change login email' : 'Authenticator app',
                          ),
                          onTap: busy
                              ? null
                              : () async {
                                  final result = await showDialog<Json>(
                                    context: context,
                                    barrierDismissible: false,
                                    builder: (_) => FactorDialog(change),
                                  );
                                  if (result != null && mounted) {
                                    await run(
                                      () => account.changeEmail(result),
                                      'Sign in with your new email',
                                    );
                                  }
                                },
                        ),
                    ExpansionTile(
                      title: const Text('Change password'),
                      children: [
                        for (final (control, label) in [
                          (current, 'Current password'),
                          (next, 'New password'),
                          (confirm, 'Confirm password'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: TextField(
                              controller: control,
                              obscureText: true,
                              autocorrect: false,
                              enableSuggestions: false,
                              decoration: InputDecoration(labelText: label),
                            ),
                          ),
                        const Text(
                          'Use 12–128 characters. Changing your password signs you out on every device.',
                        ),
                        FilledButton(
                          onPressed: busy
                              ? null
                              : () => run(() async {
                                  if (next.text != confirm.text ||
                                      next.text.length < 12 ||
                                      next.text.length > 128) {
                                    throw StateError(
                                      'Check password length and confirmation.',
                                    );
                                  }
                                  await account.changePassword(
                                    current.text,
                                    next.text,
                                  );
                                }, 'Password changed'),
                          child: const Text('Change and sign out'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Active sessions',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    FutureBuilder(
                      future: sessions,
                      builder: (context, s) {
                        if (s.hasError) {
                          return TextButton(
                            onPressed: () => setState(() {
                              sessions = account.devices();
                            }),
                            child: const Text('Retry sessions'),
                          );
                        }
                        if (!s.hasData) return const LinearProgressIndicator();
                        return Column(
                          children: [
                            for (final item in s.requireData)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                trailing: item.current || item.key == null
                                    ? null
                                    : IconButton(
                                        tooltip: 'Sign out this session',
                                        icon: const Icon(Icons.logout),
                                        onPressed: busy
                                            ? null
                                            : () => run(() async {
                                                await ref
                                                    .read(apiProvider)
                                                    .call(
                                                      'auth/sessions/end',
                                                      method: 'POST',
                                                      body: {'key': item.key},
                                                    );
                                              }, 'Session signed out'),
                                      ),
                                leading: Icon(
                                  item.current
                                      ? Icons.verified_user_outlined
                                      : Icons.devices,
                                ),
                                title: Text(
                                  item.current
                                      ? 'This session'
                                      : 'Other session',
                                ),
                                subtitle: Text(
                                  '${item.trusted == null ? "" : "Trusted · ${item.trusted}\n"}Started ${item.start}\nExpires ${item.expiry}',
                                ),
                              ),
                            if (phoneDemo && androidTools && !demo)
                              for (final item in s.requireData.where(
                                (v) => v.current,
                              )) ...[
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => item.trusted == null
                                            ? trust(
                                                'trust',
                                                'Trust this device',
                                              )
                                            : trust(
                                                'forget',
                                                'Remove device trust',
                                              ),
                                  child: Text(
                                    item.trusted == null
                                        ? 'Trust this device'
                                        : 'Remove device trust',
                                  ),
                                ),
                                if (s.requireData.any(
                                  (v) => !v.current && v.trusted == null,
                                ))
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : () => trust(
                                            'endUnknown',
                                            'Sign out untrusted devices',
                                          ),
                                    child: const Text(
                                      'Sign out untrusted devices',
                                    ),
                                  ),
                              ],
                            if (s.requireData.length > 1)
                              OutlinedButton(
                                onPressed: busy
                                    ? null
                                    : () => run(
                                        account.endOthers,
                                        'Other sessions signed out',
                                      ),
                                child: const Text('Sign out other sessions'),
                              ),
                          ],
                        );
                      },
                    ),
                    ExpansionTile(
                      title: const Text('Recent sign-ins'),
                      subtitle: const Text(
                        'Last 20 retained sessions · local time',
                      ),
                      children: [
                        FutureBuilder<List<String>>(
                          future: signIns,
                          builder: (_, snap) => snap.hasError
                              ? const Text('Could not load history')
                              : snap.hasData
                              ? Column(
                                  children: [
                                    for (final d in snap.data!) Text(d),
                                  ],
                                )
                              : const LinearProgressIndicator(),
                        ),
                      ],
                    ),
                    const Divider(height: 38),
                    TextButton.icon(
                      onPressed: busy
                          ? null
                          : () => showDialog<void>(
                              context: context,
                              animationStyle: finModalMotion(context),
                              builder: (_) => const EraseDialog(),
                            ),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete account…'),
                    ),
                  ],
                  if (session?['demoAdmin'] == true) ...[
                    if (phoneDemo && session?['guest'] != true)
                      TextButton.icon(
                        onPressed: busy ? null : () => group(demo),
                        icon: const Icon(Icons.group_add_outlined, size: 18),
                        label: Text(
                          demo ? 'Invite a phone' : 'Join a simulation',
                        ),
                      ),
                    if (demo && session?['guest'] != true)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => toggleDemo(true, reset: true),
                        child: const Text('Reset simulation'),
                      ),
                    const Divider(height: 36),
                    TextButton.icon(
                      icon: busy
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.tune, size: 17),
                      label: Text(
                        busy ? 'Please wait…' : 'Advanced Demo Tools',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      onPressed: busy ? null : () => toggleDemo(demo),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
