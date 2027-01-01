import 'package:flutter/material.dart';

/// Runs only on entry or a destination change. Never keeps a second route alive.
class FinReveal extends StatefulWidget {
  const FinReveal({
    super.key,
    required this.child,
    this.destination,
    this.distance = 12,
  });
  final Widget child;
  final Object? destination;
  final double distance;

  @override
  State<FinReveal> createState() => _FinRevealState();
}

class _FinRevealState extends State<FinReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );
  bool? reduced;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final off = MediaQuery.disableAnimationsOf(context);
    if (off) {
      progress.value = 1;
    } else if (reduced == null) {
      progress.forward();
    }
    reduced = off;
  }

  @override
  void didUpdateWidget(FinReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.destination != widget.destination && reduced == false) {
      progress.forward(from: 0);
    }
  }

  @override
  void dispose() {
    progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: progress,
    child: widget.child,
    builder: (_, child) {
      final t = Curves.easeOutCubic.transform(progress.value);
      return Transform.translate(
        offset: Offset(0, (1 - t) * widget.distance),
        child: Opacity(opacity: .65 + .35 * t, child: child),
      );
    },
  );
}

class FinPress extends StatefulWidget {
  const FinPress({required this.child, super.key});
  final Widget child;
  @override
  State<FinPress> createState() => _FinPressState();
}

class _FinPressState extends State<FinPress> {
  bool down = false, hover = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => hover = true),
    onExit: (_) => setState(() => hover = false),
    child: Listener(
      onPointerDown: (_) => setState(() => down = true),
      onPointerUp: (_) => setState(() => down = false),
      onPointerCancel: (_) => setState(() => down = false),
      child: AnimatedScale(
        scale: MediaQuery.disableAnimationsOf(context)
            ? 1
            : down
            ? .956
            : hover
            ? 1.025
            : 1,
        curve: Curves.easeOutCubic,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : Duration(milliseconds: down ? 90 : 210),
        child: widget.child,
      ),
    ),
  );
}

/// A short, finite entrance. No timers or delayed input handling.
class ActionEntrance extends StatelessWidget {
  const ActionEntrance(this.index, {required this.child, super.key});
  final int index;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 400 + index.clamp(0, 5) * 55),
      curve: Interval(.09 * index.clamp(0, 5), 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (_, value, body) => Transform.translate(
        offset: Offset(0, (1 - value) * 14),
        child: Transform.scale(scale: .94 + .06 * value, child: body),
      ),
    );
  }
}

/// Contrasting engraved-style shortcut buttons in both themes.
class ActionEmblem extends StatelessWidget {
  const ActionEmblem(this.icon, this.index, {super.key});
  final IconData icon;
  final int index;
  @override
  Widget build(BuildContext context) {
    final (bright, deep) = const [
      (0xff168662, 0xff03543d),
      (0xffcc7146, 0xff933f28),
      (0xff367da2, 0xff174563),
      (0xff8070b7, 0xff4a4081),
    ][index % 4];
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(bright), Color(deep)],
        ),
        border: Border.all(color: Colors.white24),
        boxShadow: [
          BoxShadow(
            color: Color(deep).withValues(alpha: .24),
            offset: const Offset(0, 4),
            blurRadius: 8,
            spreadRadius: -2,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(icon, size: 21, color: Colors.white),
      ),
    );
  }
}
