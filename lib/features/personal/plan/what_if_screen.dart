import '../../planner/position.dart';
import "../../planner/register.dart";
import "../../planner/loan.dart";
import "../../../finance/domain/profile.dart";

import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../finance/domain/money.dart';
import '../../../finance/domain/purchase.dart';
import '../../../shared/widgets/dashboard_design.dart';
import '../../../shared/widgets/financial_view.dart';
import '../../../shared/widgets/finsight_section_card.dart';
import 'planning_sections.dart';

import '../reports.dart';
import 'scenarios.dart';

class WhatIfScreen extends StatefulWidget {
  const WhatIfScreen({super.key, this.section = PlanSection.purchase});
  final PlanSection section;

  @override
  State<WhatIfScreen> createState() => _WhatIfScreenState();
}

class _WhatIfScreenState extends State<WhatIfScreen> {
  int get section => widget.section.index;
  final input = TextEditingController();
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FinancialView(
      builder: (data, demo) {
        final amount = input.text;
        final cost = parseAmount(amount);
        final result = cost == null ? null : PurchaseImpact(data, cost);
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (i, label) in const [
                        'What if',
                        'Budgets',
                        'Bills',
                        'Goals',
                        'Insurance',
                      ].indexed)
                        ChoiceChip(
                          showCheckmark: false,
                          selectedColor: Theme.of(context).colorScheme.primary,
                          shape: const StadiumBorder(),
                          label: Text(
                            label,
                            style: TextStyle(
                              color: section == i
                                  ? Colors.white
                                  : Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          selected: section == i,
                          onSelected: (_) =>
                              context.go(AppRoutes.plan(PlanSection.values[i])),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (section == 0) ...[
                    Wrap(
                      spacing: 8,
                      children: [
                        if (!demo) const RegisterLink(ProfileType.personal),
                        if (!demo)
                          FilledButton.tonalIcon(
                            icon: const Icon(Icons.account_balance_outlined),
                            label: const Text('Net worth'),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const PositionScreen(),
                              ),
                            ),
                          ),
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.calculate_outlined),
                          label: const Text("Loan planner"),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const LoanPlanner(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (section == 4) ...[
                    const DashboardBanner(
                      'Your protection',
                      'Keep policies, documents and renewal dates together.',
                      art: Padding(
                        padding: EdgeInsets.only(right: 18),
                        child: Icon(
                          Icons.verified_user_outlined,
                          color: AppColors.mint,
                          size: 62,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (section != 0)
                    PlanningSections(data, section)
                  else if (!demo)
                    Scenarios(key: ObjectKey(data))
                  else ...[
                    Text(
                      'What if I buy it?',
                      style: AppTypography.headline.onSurface(context),
                    ),
                    const SizedBox(height: 8),
                    if (demo)
                      Text(
                        demoNote,
                        style: AppTypography.caption.onSurface(context),
                      ),
                    const SizedBox(height: 20),
                    FinsightSectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            controller: input,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'Purchase amount',
                              prefixText: '₹ ',
                              hintText: '2500.00',
                              errorMaxLines: 3,
                              errorText: amount.isNotEmpty && cost == null
                                  ? 'Enter a positive amount with up to 10 digits and 2 decimal places, without commas.'
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Preview a one-time expense this month. Your records stay unchanged.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    FinsightSectionCard(
                      color: AppColors.mint,
                      title: result == null
                          ? 'Before purchase'
                          : 'After purchase',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (result != null)
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                '${result.verdict} · ${result.reason}',
                                style: AppTypography.subtitle.onSurface(
                                  context,
                                ),
                              ),
                            ),
                          _metric(
                            'Available balance',
                            data.totalBalance,
                            result?.balance,
                          ),
                          if (data.period.active)
                            _metric(
                              'Monthly budget left',
                              data.budget.remaining,
                              result?.budget,
                            ),
                          _metric('Unpaid commitments', data.reserved, null),
                          _metric(
                            'Safe to spend',
                            data.safeToSpend,
                            result?.allowance,
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (!demo) ...[
                    const SizedBox(height: 16),
                    const Highlights(plan: true),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _metric(
    String label,
    MonetaryAmount initial,
    MonetaryAmount? remaining,
  ) {
    final shortfall = (remaining ?? initial).minor < 0;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        children: [
          Text(label),
          Text(
            shortfall
                ? '${formatRupees((remaining ?? initial).abs())} short'
                : formatRupees(remaining ?? initial),
            style: AppTypography.subtitle.onSurface(context),
          ),
        ],
      ),
    );
  }
}
