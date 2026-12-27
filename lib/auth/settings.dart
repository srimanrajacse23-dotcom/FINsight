import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'session.dart';
import '../app/privacy.dart';
import 'erase_dialog.dart';

class AccountSettings extends ConsumerStatefulWidget {
  const AccountSettings({super.key});
  @override
  ConsumerState<AccountSettings> createState() => _AccountSettingsState();
}

class _AccountSettingsState extends ConsumerState<AccountSettings> {
  final current = TextEditingController(),
      next = TextEditingController(),
      confirm = TextEditingController();
  late final name = TextEditingController(
    text: ref.read(sessionProvider).value?['name'],
  );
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
      setState(() => sessions = ref.read(sessionProvider.notifier).devices());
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

  @override
  Widget build(BuildContext context) {
    final account = ref.read(sessionProvider.notifier);
    final privacy = PrivacyCover.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Account settings')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  ref.watch(sessionProvider).value?['email'] ?? '',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: name,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Display name'),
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
                    title: const Text('Cover when in background'),
                    subtitle: const Text(
                      'For this session. Anyone can reveal the screen.',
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
                        onPressed: () =>
                            setState(() => sessions = account.devices()),
                        child: const Text('Retry sessions'),
                      );
                    }
                    if (!s.hasData) return const LinearProgressIndicator();
                    return Column(
                      children: [
                        for (final item in s.requireData)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              item.current
                                  ? Icons.verified_user_outlined
                                  : Icons.devices,
                            ),
                            title: Text(
                              item.current ? 'This session' : 'Other session',
                            ),
                            subtitle: Text(
                              'Started ${item.start}\nExpires ${item.expiry}',
                            ),
                          ),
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
                const Divider(height: 38),
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => showDialog<void>(
                          context: context,
                          builder: (_) => const EraseDialog(),
                        ),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete account…'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
