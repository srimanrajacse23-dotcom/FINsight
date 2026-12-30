import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../app/private_cache.dart';
import '../app/theme/app_theme.dart';
import 'session.dart';

// An Android device check on restored sessions, independent of the temporary
// screen cover. Both private simulations and ordinary views use the same owner.
class DeviceLock extends ConsumerStatefulWidget {
  const DeviceLock({super.key, required this.owner, required this.child});
  final String owner;
  final Widget child;
  static DeviceLockState? of(BuildContext context) =>
      context.findAncestorStateOfType<DeviceLockState>();
  @override
  ConsumerState<DeviceLock> createState() => DeviceLockState();
}

class DeviceLockState extends ConsumerState<DeviceLock>
    with WidgetsBindingObserver {
  late final store = PrivateCache(widget.owner, 'device');
  bool enabled = false, loading = true, locked = true, busy = false;
  String? message;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  Future<void> load() async {
    try {
      final data = await store.read();
      if (mounted) {
        setState(() {
          enabled = data?['enabled'] == true;
          locked = enabled;
          loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          enabled = true;
          locked = true;
          loading = false;
          message = 'Could not read device settings. Unlock or sign out.';
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (enabled && state == AppLifecycleState.paused && !locked) {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() => locked = true);
    }
  }

  Future<bool> verify() async {
    try {
      return await LocalAuthentication().authenticate(
            localizedReason: 'Confirm your device unlock to access FINsight',
          ) &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    } on Exception {
      return false;
    }
  }

  Future<bool> configure(bool value) async {
    if (busy) return false;
    busy = true;
    try {
      if (!await verify() || !mounted) return false;
      if (!await store.save(value ? {'enabled': true} : null) || !mounted) {
        return false;
      }
      setState(() => enabled = value);
      return true;
    } finally {
      busy = false;
    }
  }

  Future<void> unlock() async {
    if (busy) return;
    setState(() => busy = true);
    final ok = await verify();
    if (mounted) {
      setState(() {
        busy = false;
        locked = !ok;
        message = ok ? null : 'Device unlock was not confirmed.';
      });
    }
  }

  Future<void> logout() async {
    setState(() => busy = true);
    try {
      await ref.read(sessionProvider.notifier).logout();
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          message = 'Connect to sign out and retry.';
        });
      }
    }
  }

  bool revealed = false;
  @override
  Widget build(BuildContext context) {
    if (!locked) revealed = true;
    return Stack(
      textDirection: TextDirection.ltr,
      fit: StackFit.expand,
      children: [
        if (revealed)
          ExcludeFocus(
            excluding: locked,
            child: Offstage(offstage: locked, child: widget.child),
          ),
        if (locked)
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            home: Scaffold(
              body: SafeArea(
                child: Center(
                  child: loading
                      ? const CircularProgressIndicator()
                      : SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.lock_outline, size: 44),
                              const SizedBox(height: 18),
                              const Text(
                                'FINsight is locked',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (message != null) Text(message!),
                              const SizedBox(height: 24),
                              FilledButton(
                                onPressed: busy ? null : unlock,
                                child: const Text('Unlock with device'),
                              ),
                              TextButton(
                                onPressed: busy ? null : logout,
                                child: const Text('Sign out'),
                              ),
                            ],
                          ),
                        ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
