import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../shared/widgets/finsight_section_card.dart';
import '../data/personal_dashboard_data.dart';

class BudgetProgressCard extends StatelessWidget {
  const BudgetProgressCard({super.key, required this.budget});

  final BudgetData budget;

  @override
  Widget build(BuildContext context) {
    final isOverBudget = budget.isOverBudget;
    final progressColor = isOverBudget
        ? AppColors.expense
        : budget.percentUsed >= 80
        ? AppColors.gold
        : AppColors.positive;

    final progress = budget.monthlyBudget <= 0
        ? 0.0
        : (budget.spent / budget.monthlyBudget).clamp(0.0, 1.0);

    final remaining = budget.remaining;

    return FinsightSectionCard(
      title: 'Monthly budget',
      trailing: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: isOverBudget ? AppColors.expenseSoft : AppColors.positiveSoft,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          isOverBudget ? 'Over budget' : 'On track',
          style: AppTypography.caption.copyWith(
            color: isOverBudget ? AppColors.expense : AppColors.positive,
            fontWeight: FontWeight.w700,
            fontSize: 10,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Spent this month', style: AppTypography.caption),
                    const SizedBox(height: AppSpacing.xs),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatRupees(budget.spent),
                        style: AppTypography.headline.copyWith(
                          fontSize: 23,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'of ${formatRupees(budget.monthlyBudget)}',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 9,
              backgroundColor: AppColors.mint,
              valueColor: AlwaysStoppedAnimation<Color>(progressColor),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${budget.percentUsed}% used',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              Text(
                isOverBudget
                    ? '${formatRupees(remaining.abs())} over'
                    : '${formatRupees(remaining)} left',
                style: AppTypography.subtitle.copyWith(
                  color: isOverBudget ? AppColors.expense : AppColors.positive,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
