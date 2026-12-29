import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../finance/domain/ledger.dart';
import '../../../finance/domain/money.dart';

class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    this.now,
    this.onTap,
  });

  final Transaction transaction;
  final DateTime? now;
  final VoidCallback? onTap;

  String _formatDate(DateTime date, DateTime reference) {
    final transactionDay = DateTime(date.year, date.month, date.day);
    final currentDay = DateTime(reference.year, reference.month, reference.day);

    if (transactionDay == currentDay) return 'Today';

    if (transactionDay == currentDay.subtract(const Duration(days: 1))) {
      return 'Yesterday';
    }

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${date.day} ${months[date.month - 1]}'
        '${date.year != reference.year ? ' ${date.year}' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final credit = transaction.isCredit;
    final transfer = transaction.type == TransactionType.transfer;
    final color = transfer
        ? AppColors.forest
        : credit
        ? AppColors.positive
        : AppColors.expense;
    final backgroundColor = transfer
        ? AppColors.mint
        : credit
        ? AppColors.positiveSoft
        : AppColors.expenseSoft;

    final icon = transfer
        ? Icons.swap_horiz_rounded
        : credit
        ? Icons.arrow_downward_rounded
        : Icons.arrow_upward_rounded;

    final sign = transfer
        ? '↔ '
        : credit
        ? '+'
        : '−';
    final date = _formatDate(transaction.date.toLocal(), now ?? DateTime.now());

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: backgroundColor,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transaction.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.subtitle
                          .onSurface(context)
                          .copyWith(fontSize: 14),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      transaction.status == TransactionStatus.posted
                          ? '${transaction.category} · $date'
                          : '${transaction.status.name.toUpperCase()} · $date',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption.onSurface(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 128),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$sign${formatRupees(transaction.amount)}',
                    maxLines: 1,
                    style: AppTypography.subtitle
                        .onSurface(context)
                        .copyWith(
                          decoration:
                              transaction.status == TransactionStatus.reversed
                              ? TextDecoration.lineThrough
                              : null,
                          color: color,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
