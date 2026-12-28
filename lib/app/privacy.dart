import 'dart:async';

import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

/// Session-local display cover. This deliberately makes no authentication claim.
class PrivacyCover extends StatefulWidget {
  const PrivacyCover({required this.child, super.key});
  final Widget child;
  static PrivacyCoverState? of(BuildContext context) =>
      context.findAncestorStateOfType<PrivacyCoverState>();
  @override
  PrivacyCoverState createState() => PrivacyCoverState();
}

class PrivacyCoverState extends State<PrivacyCover>
    with WidgetsBindingObserver {
  Timer? timer;
  bool idle = false, biometric = false, authenticating = false;
  final _auth = LocalAuthentication();
  Future<void> unlockWithDevice() async {
    if (!hasPin || !biometric || !hidden || authenticating) return;
    setState(() => authenticating = true);
    try {
      final verified = await _auth.authenticate(
        localizedReason: 'Reveal your FINsight screen',
        biometricOnly: true,
      );
      if (mounted &&
          verified &&
          hidden &&
          biometric &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _reveal();
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Use your session PIN');
      }
    } finally {
      if (mounted) {
        setState(() => authenticating = false);
      }
    }
  }

  String? _pin;
  bool get hasPin => _pin != null;
  final entry = TextEditingController();
  String? error;
  void configure(String? value) {
    _pin = value;
    biometric = false;
    activity();
  }

  void activity() {
    timer?.cancel();
    if (idle && !hidden) {
      timer = Timer(const Duration(minutes: 5), cover);
    }
  }

  void reveal() {
    if (hasPin && entry.text != _pin) {
      entry.clear();
      setState(() => error = 'Check your session PIN');
      return;
    }
    _reveal();
  }

  void _reveal() {
    entry.clear();
    setState(() {
      hidden = false;
      error = null;
    });
    activity();
  }

  bool automatic = false;
  bool hidden = false;
  bool reduceMotion = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    timer?.cancel();
    entry.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (automatic &&
        (state == AppLifecycleState.hidden ||
            state == AppLifecycleState.paused)) {
      cover();
    }
  }

  void cover() {
    FocusManager.instance.primaryFocus?.unfocus();
    timer?.cancel();
    entry.clear();
    setState(() => hidden = true);
  }

  void preferences({bool? auto, bool? reduce, bool? inactivity}) =>
      setState(() {
        automatic = auto ?? automatic;
        idle = inactivity ?? idle;
        activity();
        reduceMotion = reduce ?? reduceMotion;
      });
  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => activity(),
    onPointerSignal: (_) => activity(),
    child: Focus(
      canRequestFocus: false,
      onKeyEvent: (_, _) {
        activity();
        return KeyEventResult.ignored;
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: hidden,
            child: Offstage(
              offstage: hidden,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  disableAnimations:
                      reduceMotion || MediaQuery.disableAnimationsOf(context),
                ),
                child: widget.child,
              ),
            ),
          ),
          if (hidden)
            Material(
              color: const Color(0xff0a3b2a),
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.visibility_off_outlined,
                        size: 42,
                        color: Colors.white,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'FINsight · Screen hidden',
                        style: TextStyle(fontSize: 21, color: Colors.white),
                      ),
                      const SizedBox(height: 20),
                      if (hasPin)
                        SizedBox(
                          width: 220,
                          child: TextField(
                            controller: entry,
                            obscureText: true,
                            autocorrect: false,
                            enableSuggestions: false,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Session PIN',
                              errorText: error,
                            ),
                            onSubmitted: (_) => reveal(),
                          ),
                        ),
                      if (hasPin && biometric)
                        FilledButton.tonalIcon(
                          onPressed: authenticating ? null : unlockWithDevice,
                          icon: const Icon(Icons.fingerprint),
                          label: const Text('Use biometrics'),
                        ),
                      FilledButton.tonal(
                        onPressed: authenticating ? null : reveal,
                        child: const Text('Reveal screen'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
