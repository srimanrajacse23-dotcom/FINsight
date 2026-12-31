import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'session.dart';
import 'api_client.dart';

class FactorDialog extends ConsumerStatefulWidget {
  const FactorDialog(this.change, {super.key});
  final bool change;
  @override
  ConsumerState<FactorDialog> createState() => _FactorState();
}

class _FactorState extends ConsumerState<FactorDialog> {
  final password = TextEditingController(),
      otp = TextEditingController(),
      email = TextEditingController(),
      confirm = TextEditingController();
  bool busy = true, enabled = false, done = false;
  String? secret, error;
  bool? recoveryAvailable;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final d = await ref.read(apiProvider).call('auth/factor');
      enabled = d['enabled'] == true;
      recoveryAvailable = d['recoveryAvailable'] as bool?;
    } catch (_) {
      done = true;
      error = 'Could not load account security. Close and retry.';
    }
    if (mounted) {
      setState(() {
        busy = false;
      });
    }
  }

  @override
  void dispose() {
    for (final c in [password, otp, email, confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final details = <String, dynamic>{
      'password': password.text,
      if (enabled || secret != null) 'code': otp.text.trim(),
    };
    if (widget.change) {
      if (email.text.trim() != confirm.text.trim() ||
          !email.text.contains('@')) {
        setState(() {
          error = 'Enter the same valid email twice.';
        });
        return;
      }
      Navigator.pop<Json>(context, {...details, 'email': email.text.trim()});
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await ref
          .read(apiProvider)
          .call(
            'auth/factor',
            method: 'POST',
            body: {
              ...details,
              'action': enabled
                  ? 'disable'
                  : secret == null
                  ? 'begin'
                  : 'enable',
            },
          );
      if (result['key'] != null) {
        secret = result['key'];
      } else {
        secret = null;
        done = true;
        enabled = !enabled;
      }
    } catch (e) {
      error = e is StateError
          ? e.message
          : 'Could not confirm settings. Reopen to check.';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = Uri.encodeComponent(
      ref.read(apiProvider).user?['email'] as String? ?? '',
    );
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(widget.change ? 'Change login email' : 'Authenticator app'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy) const LinearProgressIndicator(),
            if (done && error == null)
              Text(
                'Authenticator ${enabled ? "enabled" : "disabled"}. Other sessions were signed out.',
              ),
            if (!done && !busy) ...[
              if (recoveryAvailable != null)
                Text(
                  recoveryAvailable! ? 'A one-time recovery code is active.' : 'No recovery code saved. Generate one in Settings before you lose access.',
                ),
              if (widget.change) ...[
                const Text(
                  'Changing your email signs out all devices and cancels your recovery code. Generate a new one after signing in. The demo cannot verify mailbox ownership.',
                ),
                for (final (c, h) in [
                  (email, 'New email'),
                  (confirm, 'Confirm email'),
                ])
                  TextField(
                    controller: c,
                    decoration: InputDecoration(labelText: h),
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                  ),
              ] else if (enabled)
                const Text(
                  'Two-step sign-in is on. Enter your password and current code to turn it off.',
                )
              else if (secret == null)
                const Text(
                  'Save a one-time recovery code in Settings before starting. Use an authenticator you already have. Changing this setting signs out other sessions.',
                )
              else ...[
                const Text(
                  'Scan or enter the key in your authenticator within ten minutes. Keep it private. Use a fresh code on your next sign-in.',
                ),
                Container(
                  color: Colors.white,
                  child: QrImageView(
                    size: 190,
                    data:
                        'otpauth://totp/FINsight:$label?secret=$secret&issuer=FINsight&digits=6&period=30',
                  ),
                ),
                SelectableText(secret!),
              ],
              TextField(
                controller: password,
                decoration: const InputDecoration(
                  labelText: 'Current password',
                ),
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
              ),
              if (enabled || secret != null)
                TextField(
                  controller: otp,
                  decoration: const InputDecoration(labelText: '6-digit code'),
                  keyboardType: TextInputType.number,
                  autocorrect: false,
                ),
            ],
            if (error != null) Text(error!),
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          if (!done && !busy)
            FilledButton(
              onPressed: submit,
              child: Text(
                widget.change
                    ? 'Change and sign out'
                    : enabled
                    ? 'Disable'
                    : secret == null
                    ? 'Set up'
                    : 'Enable',
              ),
            ),
        ],
      ),
    );
  }
}
