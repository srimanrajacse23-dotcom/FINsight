import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../finance/domain/ledger.dart';
import '../../../shared/widgets/dashboard_design.dart';
import '../transaction_dialog.dart';

class QuickActions extends StatelessWidget {
  const QuickActions({super.key, required this.snapshot});
  final FinancialSnapshot snapshot;
  @override
  Widget build(BuildContext context) => ActionTiles([
    (
      Icons.south_west_rounded,
      'Add Income',
      () => openTransaction(context, snapshot, TransactionType.income),
    ),
    (
      Icons.add_box_outlined,
      'Add Expense',
      () => openTransaction(context, snapshot, TransactionType.expense),
    ),
    (
      Icons.receipt_long_outlined,
      'History',
      () => context.go(AppRoutes.profileTab('personal', AppRoutes.tabTrack)),
    ),
    (
      Icons.calculate_outlined,
      'What if',
      () => context.go(AppRoutes.profileTab('personal', AppRoutes.tabPlan)),
    ),
  ]);
}
