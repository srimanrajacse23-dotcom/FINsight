import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import 'data/personal_dashboard_data.dart';
import 'widgets/balance_card.dart';
import 'widgets/budget_progress_card.dart';
import 'widgets/cashflow_summary.dart';
import 'widgets/dashboard_header.dart';
import 'widgets/financial_health_card.dart';
import 'widgets/quick_actions.dart';
import 'widgets/recent_transactions.dart';

class PersonalHomeScreen extends StatelessWidget {
  const PersonalHomeScreen({super.key, this.now});

  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final currentTime = now ?? DateTime.now();
    final dashboard = PersonalDashboardData.demo(now: currentTime);

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.lg,
              AppSpacing.page,
              AppSpacing.xxxl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DashboardHeader(now: currentTime),

                const SizedBox(height: AppSpacing.xl),

                BalanceCard(
                  totalBalance: dashboard.totalBalance,
                  safeToSpend: dashboard.safeToSpend,
                ),

                const SizedBox(height: AppSpacing.lg),

                const QuickActions(),

                const SizedBox(height: AppSpacing.xl),

                CashflowSummary(cashflow: dashboard.cashflow),

                const SizedBox(height: AppSpacing.lg),

                BudgetProgressCard(budget: dashboard.budget),

                const SizedBox(height: AppSpacing.lg),

                FinancialHealthCard(health: dashboard.health),

                const SizedBox(height: AppSpacing.lg),

                RecentTransactions(
                  transactions: dashboard.recentTransactions,
                  maxItems: 5,
                  now: currentTime,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
