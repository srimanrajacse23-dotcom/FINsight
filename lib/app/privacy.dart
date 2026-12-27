import 'package:flutter/material.dart';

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
    setState(() => hidden = true);
  }

  void preferences({bool? auto, bool? reduce}) => setState(() {
    automatic = auto ?? automatic;
    reduceMotion = reduce ?? reduceMotion;
  });
  @override
  Widget build(BuildContext context) => Stack(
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
                FilledButton.tonal(
                  onPressed: () => setState(() => hidden = false),
                  child: const Text('Reveal screen'),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}
