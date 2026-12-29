import 'package:flutter/material.dart';

/// Retain the interactive back gesture on Apple platforms. Elsewhere, leave
/// the previous page stationary and bring the new content in from the edge.
class FinTransitions extends PageTransitionsBuilder {
  const FinTransitions();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final platform = Theme.of(context).platform;
    if (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS) {
      return const PageTransitionsTheme().buildTransitions(
        route,
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    if (route.isFirst) return child;
    final ease = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: ease,
      child: SlideTransition(
        textDirection: Directionality.of(context),
        position: ease.drive(
          Tween(begin: const Offset(.075, 0), end: Offset.zero),
        ),
        child: child,
      ),
    );
  }
}
