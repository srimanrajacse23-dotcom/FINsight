import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'session.dart';

class EraseDialog extends ConsumerStatefulWidget {
  const EraseDialog({super.key});
  @override
  ConsumerState<EraseDialog> createState() => _EraseState();
}

class _EraseState extends ConsumerState<EraseDialog> {
  final password = TextEditingController();
  bool confirmed = false, busy = false;
  String? error;
  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> erase() async {
    if (!confirmed || busy) return;
    setState(() => busy = true);
    try {
      await ref.read(sessionProvider.notifier).erase(password.text);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is StateError ? e.message : 'Deletion failed. Retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Account settings'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(ref.watch(sessionProvider).value?['email'] ?? ''),
          const Text(
            'Permanently delete this account, all four profiles, transactions, documents and saved forecasts. All sessions end. Existing backups may retain copies.',
          ),
          TextField(
            controller: password,
            enabled: !busy,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Current password'),
          ),
          TextField(
            enabled: !busy,
            onChanged: (v) => setState(() => confirmed = v == 'DELETE'),
            decoration: const InputDecoration(
              labelText: 'Type DELETE to confirm',
            ),
          ),
          if (error != null) Text(error!),
        ],
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: confirmed && !busy ? erase : null,
          child: const Text('Delete account'),
        ),
      ],
    ),
  );
}
