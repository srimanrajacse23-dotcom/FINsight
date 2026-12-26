import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/constants/app_spacing.dart';

import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../finance/domain/ledger.dart';
import '../transaction_dialog.dart';

class QuickActions extends StatelessWidget {
  const QuickActions({super.key, required this.snapshot});
  final FinancialSnapshot snapshot;
  @override
  Widget build(BuildContext context) {
    final actions = [
      _QuickActionData(
        label: 'Add Income',
        icon: Icons.arrow_downward_rounded,
        color: AppColors.positive,
        background: AppColors.positiveSoft,
        onTap: () => openTransaction(context, snapshot, TransactionType.income),
      ),
      _QuickActionData(
        label: 'Add Expense',
        icon: Icons.add_rounded,
        color: AppColors.expense,
        background: AppColors.expenseSoft,
        onTap: () =>
            openTransaction(context, snapshot, TransactionType.expense),
      ),
      _QuickActionData(
        label: 'History',
        icon: Icons.receipt_long_outlined,
        color: AppColors.forest,
        background: AppColors.mint,
        onTap: () =>
            context.go(AppRoutes.profileTab('personal', AppRoutes.tabTrack)),
      ),
      _QuickActionData(
        label: 'What if',
        icon: Icons.calculate_outlined,
        color: AppColors.warningText,
        background: AppColors.goldSoft,
        onTap: () =>
            context.go(AppRoutes.profileTab('personal', AppRoutes.tabPlan)),
      ),
    ];

    return Row(
      children: [
        for (var index = 0; index < actions.length; index++) ...[
          if (index > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _QuickActionButton(
              action: actions[index],
              onTap: actions[index].onTap,
            ),
          ),
        ],
      ],
    );
  }
}

class _QuickActionData {
  const _QuickActionData({
    required this.label,
    required this.onTap,
    required this.icon,
    required this.color,
    required this.background,
  });

  final VoidCallback onTap;
  final String label;
  final IconData icon;
  final Color color;
  final Color background;
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({required this.action, required this.onTap});

  final _QuickActionData action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Column(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: action.background,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Icon(action.icon, color: action.color, size: 22),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                action.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTypography.caption.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
