import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import '../../shared/widgets/financial_view.dart';
import 'widgets/recent_transactions.dart';

class TrackScreen extends StatelessWidget {
  const TrackScreen({super.key});
  @override
  Widget build(BuildContext context) => FinancialView(
    builder: (data, demo) => SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.page),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              if (demo)
                const Padding(
                  padding: EdgeInsets.only(bottom: AppSpacing.md),
                  child: Text(demoNote),
                ),
              RecentTransactions(
                title: 'Posted transactions',
                transactions: data.recentTransactions,
                maxItems: null,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
