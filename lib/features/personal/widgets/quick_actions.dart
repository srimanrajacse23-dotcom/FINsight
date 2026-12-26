import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/constants/app_spacing.dart';

class QuickActions extends StatelessWidget {
  const QuickActions({super.key});

  void _showDemoMessage(BuildContext context, String action) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '$action is a demo action. No real money is transferred.',
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.forestDeep,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final actions = [
      _QuickActionData(
        label: 'Send',
        icon: Icons.arrow_upward_rounded,
        color: AppColors.forest,
        background: AppColors.mint,
      ),
      _QuickActionData(
        label: 'Receive',
        icon: Icons.arrow_downward_rounded,
        color: AppColors.positive,
        background: AppColors.positiveSoft,
      ),
      _QuickActionData(
        label: 'Bills',
        icon: Icons.receipt_long_outlined,
        color: AppColors.gold,
        background: AppColors.goldSoft,
      ),
      _QuickActionData(
        label: 'Add Expense',
        icon: Icons.add_rounded,
        color: AppColors.forestMid,
        background: AppColors.surface,
      ),
    ];

    return Row(
      children: [
        for (var index = 0; index < actions.length; index++) ...[
          if (index > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _QuickActionButton(
              action: actions[index],
              onTap: () => _showDemoMessage(context, actions[index].label),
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
    required this.icon,
    required this.color,
    required this.background,
  });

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
                maxLines: 1,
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
