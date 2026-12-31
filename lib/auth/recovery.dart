import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'session.dart';

class RecoveryDialog extends ConsumerStatefulWidget {
  const RecoveryDialog({super.key, this.email});
  final String? email;
  @override
  ConsumerState<RecoveryDialog> createState() => _RecoveryState();
}

class _RecoveryState extends ConsumerState<RecoveryDialog> {
  late final email = TextEditingController(text: widget.email);
  final otp = TextEditingController();
  final code = TextEditingController(),
      password = TextEditingController(),
      repeat = TextEditingController();
  bool busy = false, done = false;
  bool get reset => widget.email != null;
  String? message;
  @override
  void dispose() {
    for (final c in [email, code, password, repeat, otp]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    if (password.text.length < 12 ||
        password.text.length > 128 ||
        reset &&
            (password.text != repeat.text ||
                code.text.trim().length != 40 ||
                email.text.trim().isEmpty)) {
      setState(() {
        message = 'Check your entries. Passwords must have 12–128 characters and match.';
      });
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final api = ref.read(apiProvider);
      if (reset) {
        await api.recover(email.text.trim(), code.text.trim(), password.text);
        message = 'Password reset. Sign in with the new password. Generate a new code in Settings.';
      } else {
        final result = await api.call(
          'auth/recovery-code',
          method: 'POST',
          body: {
            'password': password.text,
            if (otp.text.trim().isNotEmpty) 'code': otp.text.trim(),
          },
        );
        message = result['code'];
      }
      done = true;
    } catch (e) {
      if (mounted) otp.clear();
      message = e is StateError
          ? e.message
          : 'Could not confirm the change. Check your connection.';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      scrollable: true,
      title: Text(reset ? 'Reset password' : 'One-time recovery code'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            reset
                ? 'Use the private code generated in Settings. Resetting removes the authenticator and signs out all sessions.'
                : 'Keep this code outside FINsight. Anyone with it and your email can reset your password. A new code, email change or password change invalidates your previous code.',
          ),
          if (!done)
            for (final (c, label) in [
              if (reset) (email, 'Account email'),
              if (reset) (code, 'Recovery code'),
              (password, reset ? 'New password' : 'Current password'),
              if (reset) (repeat, 'Confirm new password'),
              if (!reset) (otp, 'Authenticator code if enabled'),
            ])
              TextField(
                controller: c,
                enabled: !busy,
                autocorrect: false,
                enableSuggestions: false,
                obscureText: c != email,
                decoration: InputDecoration(labelText: label),
              ),
          if (busy) const LinearProgressIndicator(),
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: done && !reset
                  ? SelectableText(
                      message!,
                      style: const TextStyle(fontFamily: 'monospace'),
                    )
                  : Text(message!),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(done ? 'Done' : 'Cancel'),
        ),
        if (!done)
          FilledButton(
            onPressed: busy ? null : submit,
            child: Text(reset ? 'Reset password' : 'Generate code'),
          ),
      ],
    ),
  );
}
