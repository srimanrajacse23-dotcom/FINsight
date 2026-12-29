import '../dashboard/personalise.dart';
import '../../finance/domain/profile.dart';
import '../../shared/widgets/finsight_section_card.dart';
import '../insights/centre.dart';
import 'receipts.dart';
import 'life_plan.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/session.dart';
import '../../core/responsive/finsight_layout.dart';
import 'widgets/spending_details.dart';
import '../../finance/domain/money.dart';
import 'plan/editor.dart';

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
        final next = dashboard.upcoming.firstOrNull;
        final wide =
            !demo &&
            FinLayout.formFactor(context) == FinFormFactor.desktop &&
            MediaQuery.textScalerOf(context).scale(16) < 22;
        final primary = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HomeShelf(ProfileType.personal),
            BalanceCard(
              demo: demo,
              totalBalance: dashboard.totalBalance,
              safeToSpend: dashboard.safeToSpend,
              explain: () => spendingDetails(context, dashboard),
            ),
            const SizedBox(height: 16),
            QuickActions(snapshot: dashboard),
            if (!demo) ...[
              FirstSteps(dashboard),
              const SizedBox(height: 14),
              FinsightSectionCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.document_scanner_outlined),
                      title: const Text('Receipts & review'),
                      subtitle: const Text(
                        'Scan receipts and check flagged expenses',
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ReceiptScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.savings_outlined),
                      title: const Text('Personal planning'),
                      subtitle: const Text(
                        'Debts, subscriptions and emergency fund',
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const LifePlanScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.calendar_month_outlined),
                      title: const Text('Money centre'),
                      subtitle: const Text(
                        'Calendar, alerts, search, reports and vault',
                      ),
                      onTap: () => openCentre(context, ProfileType.personal),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (next != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_note),
                title: Text('Next bill · ${next.name}'),
                subtitle: Text(
                  '${localDate(next.due)} · ${formatRupees(next.amount)}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go(AppRoutes.plan(PlanSection.bills)),
              ),
            CashflowSummary(cashflow: dashboard.cashflow),
          ],
        );
        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: wide ? FinLayout.contentMaxWidth : 720,
              ),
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
                    BrandHeader(
                      insights.insights,
                      hasReviews: hasReviews(dashboard),
                      onReview: () => reviewAlerts(context, dashboard),
                    ),
                    if (demo)
                      DashboardHeader(now: currentTime)
                    else
                      Consumer(
                        builder: (context, ref, _) => DashboardHeader(
                          now: currentTime,
                          name: ref.watch(sessionProvider).value?['name'],
                        ),
                      ),

                    const SizedBox(height: AppSpacing.xl),

                    Flex(
                      direction: wide ? Axis.horizontal : Axis.vertical,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 18,
                      children: [
                        if (wide) Expanded(child: primary) else primary,
                        if (wide)
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Highlights(),
                                const SizedBox(height: 14),
                                if (dashboard.period.active)
                                  BudgetProgressCard(budget: dashboard.budget),
                              ],
                            ),
                          ),
                      ],
                    ),
                    if (!wide)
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

                    Text(
                      'Quick access',
                      style: AppTypography.title.onSurface(context),
                    ),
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
                    if (!wide && dashboard.period.active)
                      BudgetProgressCard(budget: dashboard.budget)
                    else if (!dashboard.period.active)
                      const Text('No active budget · Create one in Plan'),

                    const SizedBox(height: AppSpacing.lg),

                    if (!demo) const AddAccount(),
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
