import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_shadows.dart';

import '../../core/constants/app_spacing.dart';

/// Rounded white card with an optional title row.
class FinsightSectionCard extends StatelessWidget {
  const FinsightSectionCard({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.color = AppColors.surface,
    this.padding = const EdgeInsets.all(AppSpacing.lg + 2),
  });

  final Widget child;
  final String? title;
  final Widget? trailing;
  final Color color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color == AppColors.surface
            ? Theme.of(context).colorScheme.surface
            : Theme.of(context).brightness == Brightness.dark &&
                  color == AppColors.mint
            ? Theme.of(context).colorScheme.secondaryContainer
            : color,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant
              .withValues(alpha: 0.82),
        ),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title!,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          Material(type: MaterialType.transparency, child: child),
        ],
      ),
    );
  }
}
