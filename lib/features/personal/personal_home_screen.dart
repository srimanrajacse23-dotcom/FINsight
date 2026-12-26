import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../app/theme/app_typography.dart';
import '../../core/constants/app_spacing.dart';
import '../../finance/domain/insights.dart';
import '../../shared/widgets/dashboard_design.dart';
import '../../shared/widgets/financial_view.dart';
import 'account_setup.dart';
import 'transaction_dialog.dart';
import 'widgets/balance_card.dart';
import 'widgets/budget_progress_card.dart';
import 'widgets/cashflow_summary.dart';
import 'widgets/dashboard_header.dart';
import 'widgets/financial_health_card.dart';
import 'widgets/overview.dart';
import 'widgets/quick_actions.dart';
import 'widgets/recent_transactions.dart';

import 'reports.dart';

class PersonalHomeScreen extends StatelessWidget {
  const PersonalHomeScreen({super.key, this.now});

  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final currentTime = now ?? DateTime.now();
    return FinancialView(
      builder: (dashboard, demo) {
        final insights = Insights(dashboard, includeDemoForecast: demo);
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
                    BrandHeader(insights.insights),
                    DashboardHeader(now: currentTime),

                    const SizedBox(height: AppSpacing.xl),

                    BalanceCard(
                      demo: demo,
                      totalBalance: dashboard.totalBalance,
                      safeToSpend: dashboard.safeToSpend,
                    ),

                    const SizedBox(height: AppSpacing.lg),

                    QuickActions(snapshot: dashboard),
                    if (!demo)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: AddAccount(),
                      ),

                    const SizedBox(height: AppSpacing.xl),

                    if (!demo)
                      const Highlights()
                    else
                      FinancialHealthCard(
                        health: HealthScoreData(
                          insights.score,
                          'Illustrative',
                          insights.explanation,
                        ),
                      ),
                    const SizedBox(height: AppSpacing.lg),
                    CashflowSummary(cashflow: dashboard.cashflow),

                    const SizedBox(height: AppSpacing.lg),

                    const Text('Quick access', style: AppTypography.title),
                    const SizedBox(height: AppSpacing.sm),
                    ActionTiles([
                      for (final (icon, label, section) in const [
                        (
                          Icons.account_balance_wallet_outlined,
                          'Budgets',
                          PlanSection.budgets,
                        ),
                        (Icons.flag_outlined, 'Goals', PlanSection.goals),
                        (
                          Icons.shield_outlined,
                          'Insurance',
                          PlanSection.insurance,
                        ),
                        (
                          Icons.calendar_month_outlined,
                          'Bills',
                          PlanSection.bills,
                        ),
                      ])
                        (
                          icon,
                          label,
                          () => context.go(AppRoutes.plan(section)),
                        ),
                    ], mint: true),
                    const SizedBox(height: AppSpacing.lg),
                    if (dashboard.period.active)
                      BudgetProgressCard(budget: dashboard.budget)
                    else
                      const Text('No active budget · Create one in Plan'),

                    const SizedBox(height: AppSpacing.lg),

                    Overview(dashboard, insights),
                    const SizedBox(height: AppSpacing.lg),
                    RecentTransactions(
                      transactions: dashboard.recentTransactions,
                      maxItems: 5,
                      onTransactionTap: (t) => openTransaction(
                        context,
                        dashboard,
                        t.type,
                        record: t,
                      ),
                      onSeeAll: () => context.go(
                        AppRoutes.profileTab('personal', AppRoutes.tabTrack),
                      ),
                      now: currentTime,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
