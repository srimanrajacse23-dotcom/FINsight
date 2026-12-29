import '../../../shared/widgets/fin_feedback.dart';

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../finance/domain/ledger.dart';
import '../../../finance/domain/money.dart';
import '../../../shared/widgets/finsight_section_card.dart';

class BudgetProgressCard extends StatelessWidget {
  const BudgetProgressCard({super.key, required this.budget});

  final BudgetData budget;

  @override
  Widget build(BuildContext context) {
    final isOverBudget = budget.isOverBudget;
    final progressColor = isOverBudget
        ? AppColors.expense
        : budget.nearLimit
        ? AppColors.gold
        : AppColors.positive;

    final progress = budget.usedFraction;

    final remaining = budget.remaining;

    return FinsightSectionCard(
      title: 'Monthly budget',
      trailing: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: isOverBudget
              ? AppColors.expenseSoft
              : budget.nearLimit
              ? AppColors.goldSoft
              : AppColors.positiveSoft,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          isOverBudget
              ? 'Over budget'
              : budget.nearLimit
              ? 'Near limit'
              : 'On track',
          style: AppTypography.caption
              .onSurface(context)
              .copyWith(
                color: isOverBudget
                    ? AppColors.expense
                    : budget.nearLimit
                    ? AppColors.warningText
                    : AppColors.positive,
                fontWeight: FontWeight.w700,
                fontSize: 10,
              ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Spent this month',
                      style: AppTypography.caption.onSurface(context),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatRupees(budget.spent),
                        style: AppTypography.headline
                            .onSurface(context)
                            .copyWith(
                              fontSize: 23,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                      ),
                    ),
                  ],
                ),
                Text(
                  'of ${formatRupees(budget.monthlyBudget)}',
                  style: AppTypography.caption
                      .onSurface(context)
                      .copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: FinMeter(
              semanticsLabel: 'Monthly budget',
              semanticsValue: budget.percentUsed,
              value: progress,
              minHeight: 9,
              backgroundColor: AppColors.mint,
              valueColor: AlwaysStoppedAnimation<Color>(progressColor),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                Text(
                  '${budget.percentUsed} used',
                  style: AppTypography.caption
                      .onSurface(context)
                      .copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                Text(
                  isOverBudget
                      ? '${formatRupees(remaining.abs())} over'
                      : '${formatRupees(remaining)} left',
                  style: AppTypography.subtitle
                      .onSurface(context)
                      .copyWith(
                        color: isOverBudget
                            ? AppColors.expense
                            : budget.nearLimit
                            ? AppColors.warningText
                            : AppColors.positive,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
