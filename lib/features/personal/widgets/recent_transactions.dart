import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../finance/domain/ledger.dart';
import '../../../shared/widgets/finsight_section_card.dart';
import 'transaction_tile.dart';

class RecentTransactions extends StatelessWidget {
  const RecentTransactions({
    super.key,
    required this.transactions,
    this.title = 'Recent transactions',
    this.maxItems,
    this.now,
    this.onSeeAll,
    this.onTransactionTap,
  }) : assert(maxItems == null || maxItems >= 0);

  final List<Transaction> transactions;
  final String title;
  final int? maxItems;
  final DateTime? now;
  final VoidCallback? onSeeAll;
  final ValueChanged<Transaction>? onTransactionTap;

  List<Transaction> get visibleTransactions {
    if (maxItems == null) return transactions;
    return transactions.take(maxItems!).toList();
  }

  @override
  Widget build(BuildContext context) {
    final items = visibleTransactions;

    return FinsightSectionCard(
      title: title,
      trailing: onSeeAll == null
          ? null
          : TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.forest,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
              ),
              child: Text(
                'See all',
                style: AppTypography.button.copyWith(fontSize: 12),
              ),
            ),
      child: items.isEmpty
          ? const _EmptyTransactions()
          : Column(
              children: [
                for (var index = 0; index < items.length; index++) ...[
                  TransactionTile(
                    transaction: items[index],
                    now: now,
                    onTap: onTransactionTap == null
                        ? null
                        : () => onTransactionTap!(items[index]),
                  ),
                  if (index != items.length - 1)
                    const Divider(
                      height: 1,
                      thickness: 1,
                      indent: 56,
                      color: AppColors.border,
                    ),
                ],
              ],
            ),
    );
  }
}

class _EmptyTransactions extends StatelessWidget {
  const _EmptyTransactions();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Column(
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 32,
            color: Theme.of(context).colorScheme.onSurfaceVariant
                .withValues(alpha: 0.65),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'No transactions yet',
            style: AppTypography.subtitle.onSurface(context),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Your recent activity will appear here.',
            textAlign: TextAlign.center,
            style: AppTypography.caption.onSurface(context),
          ),
        ],
      ),
    );
  }
}
