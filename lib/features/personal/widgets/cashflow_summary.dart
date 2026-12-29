import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../finance/domain/ledger.dart';
import '../../../finance/domain/money.dart';
import '../../../shared/widgets/finsight_section_card.dart';

class CashflowSummary extends StatelessWidget {
  const CashflowSummary({super.key, required this.cashflow});

  final CashflowSummaryData cashflow;

  @override
  Widget build(BuildContext context) {
    final isPositive = cashflow.net.minor >= 0;

    return FinsightSectionCard(
      title: 'Monthly cashflow',
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _CashflowItem(
                  label: 'Income',
                  amount: cashflow.income,
                  icon: Icons.south_west_rounded,
                  color: AppColors.positive,
                  background: AppColors.positiveSoft,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _CashflowItem(
                  label: 'Expenses',
                  amount: cashflow.expenses,
                  icon: Icons.north_east_rounded,
                  color: AppColors.expense,
                  background: AppColors.expenseSoft,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Net cashflow',
                  style: AppTypography.body
                      .onSurface(context)
                      .copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
              Text(
                '${isPositive ? '+' : '−'}'
                '${formatRupees(cashflow.net.abs())}',
                style: AppTypography.subtitle
                    .onSurface(context)
                    .copyWith(
                      color: isPositive
                          ? AppColors.positive
                          : AppColors.expense,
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

class _CashflowItem extends StatelessWidget {
  const _CashflowItem({
    required this.label,
    required this.amount,
    required this.icon,
    required this.color,
    required this.background,
  });

  final String label;
  final MonetaryAmount amount;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppTypography.caption.onSurface(context)),
              const SizedBox(height: AppSpacing.xs),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatRupees(amount),
                  maxLines: 1,
                  style: AppTypography.subtitle
                      .onSurface(context)
                      .copyWith(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
