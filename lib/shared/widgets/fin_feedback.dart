import 'package:flutter/material.dart';

/// Keep modal timing consistent without changing dismissal or focus rules.
AnimationStyle finModalMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? AnimationStyle.noAnimation
    : const AnimationStyle(
        duration: Duration(milliseconds: 280),
        reverseDuration: Duration(milliseconds: 210),
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );

/// The decoration interpolates, but assistive technology gets the exact
/// current value as soon as the underlying financial record changes.
class FinMeter extends StatelessWidget {
  const FinMeter({
    required this.value,
    this.color,
    this.backgroundColor,
    this.minHeight,
    this.semanticsLabel,
    this.semanticsValue,
    this.borderRadius,
    this.valueColor,
    super.key,
  });
  final double value;
  final String? semanticsLabel, semanticsValue;
  final Color? color, backgroundColor;
  final double? minHeight;
  final BorderRadiusGeometry? borderRadius;
  final Animation<Color?>? valueColor;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final target = value.clamp(0.0, 1.0);
    final bar = TweenAnimationBuilder<double>(
      key: ValueKey(reduced),
      tween: Tween(begin: reduced ? target : 0, end: target),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      builder: (_, amount, _) => LinearProgressIndicator(
        value: amount,
        semanticsLabel: semanticsLabel,
        semanticsValue: '${(target * 100).round()}%',
        minHeight: minHeight,
        borderRadius: borderRadius,
        color: color,
        backgroundColor: backgroundColor,
        valueColor: valueColor,
      ),
    );
    // The progress role accepts only 0–100%. An allocation may be exceeded,
    // so expose the ledger's percentage as text instead of a capped range.
    if (semanticsValue == null) return bar;
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: semanticsLabel,
      value: semanticsValue,
      child: bar,
    );
  }
}

/// Let a long amount use the whole line when text scaling limits the row.
class FinMetric extends StatelessWidget {
  const FinMetric(this.label, this.amount, {super.key});
  final String label, amount;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 3,
          children: [
            Text(label, style: theme.textTheme.bodyMedium),
            Text(
              amount,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
