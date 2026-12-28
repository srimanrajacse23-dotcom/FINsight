import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/domain/ledger.dart';
import '../../finance/domain/life_plan.dart';
import '../../finance/domain/money.dart';
import '../../finance/domain/planning.dart';
import '../../finance/domain/repositories.dart';
import '../../finance/domain/tools.dart';
import '../../finance/domain/work.dart';
import '../../finance/state/finance.dart';
import '../../finance/state/life_plan.dart';
import '../../finance/state/planner.dart';
import '../../shared/widgets/dashboard_design.dart';
import '../../shared/widgets/financial_view.dart';
import '../../shared/widgets/finsight_section_card.dart';
import '../planner/loan.dart';
import 'pay_screen.dart';
import 'plan/editor.dart';
import 'widgets/spending_details.dart';

part 'life_obligations.dart';

class LifePlanScreen extends ConsumerWidget {
  const LifePlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => DefaultTabController(
    length: 3,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Personal planning'),
        actions: [
          IconButton(
            tooltip: 'Refresh planning',
            onPressed: () => ref.invalidate(snapshotProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: const TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          tabs: [
            Tab(text: 'Debts'),
            Tab(text: 'Subscriptions'),
            Tab(text: 'Reserve'),
          ],
        ),
      ),
      body: FinancialView(
        builder: (data, demo) {
          if (demo) {
            return const Center(
              child: Text('Sign in to manage personal plans.'),
            );
          }
          return Consumer(
            builder: (context, ref, _) => ref
                .watch(lifePlanProvider)
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => Center(
                    child: TextButton(
                      onPressed: () => ref.invalidate(snapshotProvider),
                      child: const Text('Could not load plans. Retry'),
                    ),
                  ),
                  data: (plan) => Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 700),
                      child: TabBarView(
                        children: [
                          _Debts(data, plan.debts),
                          _Subscriptions(data, plan),
                          _Reserve(data),
                        ],
                      ),
                    ),
                  ),
                ),
          );
        },
      ),
    ),
  );
}

class _Page extends StatelessWidget {
  const _Page(this.data, this.children);
  final FinancialSnapshot data;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
    children: [
      DashboardBanner(
        '${data.safeToSpend.minor < 0 ? "Shortfall" : "Safe to spend"} · ${formatRupees(data.safeToSpend.abs())}',
        '${formatRupees(data.plan.earmarked)} set aside for goals\n${formatRupees(data.reserved)} due through month end',
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: () => spendingDetails(context, data),
          child: const Text('How this is calculated'),
        ),
      ),
      for (final child in children)
        Padding(padding: const EdgeInsets.only(bottom: 16), child: child),
    ],
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => FinsightSectionCard(
    title: title,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: children,
    ),
  );
}

class _Debts extends ConsumerWidget {
  const _Debts(this.data, this.rows);
  final FinancialSnapshot data;
  final List<DebtPlan> rows;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = rows.where((d) => d.next != null).toList();
    final history = rows.where((d) => d.next == null);
    final total = active.fold(0, (sum, d) => sum + d.outstanding);
    return _Page(data, [
      _Section('Debt tracker', [
        if (active.isEmpty)
          const Text(
            'Add an outstanding balance and its fixed monthly payment.',
          )
        else
          Text(
            '${workMoney(total)} principal left across ${active.length} active plans.',
          ),
        FilledButton.icon(
          onPressed: () {
            final id = 'debt-${newId()}';
            editRecord(
              context,
              'Add debt',
              (f) => [
                const Text(
                  'Creates monthly bills with interest, up to 480 months. Remove any existing bill for this debt first. Payments require confirmation.',
                ),
                f.text('Debt name'),
                f.amount('Outstanding principal'),
                f.text('Annual interest (%)', initial: '0'),
                f.amount('Monthly payment'),
                f.date('First payment', DateTime.now()),
              ],
              (_, f) => ref
                  .read(lifeRepositoryProvider)
                  .addDebt(
                    id,
                    f['Debt name'],
                    f.money('Outstanding principal').minor,
                    parseApr(f['Annual interest (%)']),
                    f.money('Monthly payment').minor,
                    f.dates['First payment']!,
                  ),
              action: 'Schedule bills',
              success: 'Debt schedule added',
            );
          },
          icon: const Icon(Icons.add),
          label: const Text('Add debt'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const LoanPlanner())),
          child: const Text('Calculate a monthly payment'),
        ),
        for (final d in active) ...[
          const Divider(),
          Text(d.name, style: Theme.of(context).textTheme.titleMedium),
          Text(
            '${workMoney(d.outstanding)} outstanding · ${d.rate ~/ 100}.${(d.rate % 100).toString().padLeft(2, "0")}% a year\n${d.count} payments left · ${workMoney(d.interest)} scheduled interest',
          ),
          _Bill(data, d.next!),
          TextButton(
            onPressed: () => editRecord(
              context,
              'Stop tracking ${d.name}?',
              (_) => [
                const Text(
                  'Unpaid instalments will leave your calendar and reserves. Your payment history stays intact. This does not settle a loan.',
                ),
              ],
              (_, _) => ref.read(lifeRepositoryProvider).stopDebt(d.id),
              action: 'Stop tracking',
              success: 'Unpaid instalments removed',
            ),
            child: const Text('Stop tracking'),
          ),
        ],
      ]),
      if (active.isNotEmpty) _Strategies(active),
      if (history.isNotEmpty)
        _Section('Previous plans', [
          for (final d in history)
            Text(
              '${d.name} · ${d.stopped ? "Tracking stopped" : "Paid in full"}',
            ),
        ]),
    ]);
  }
}

class _Strategies extends StatefulWidget {
  const _Strategies(this.debts);
  final List<DebtPlan> debts;
  @override
  State<_Strategies> createState() => _StrategiesState();
}

class _StrategiesState extends State<_Strategies> {
  String value = '';
  @override
  Widget build(BuildContext context) {
    final extra = value.isEmpty || value == '0' ? 0 : parseAmount(value)?.minor;
    final scheduled = widget.debts.fold(0, (v, d) => v + d.interest);
    final highest = widget.debts.fold(0, (v, d) => d.count > v ? d.count : v);
    return _Section('Compare repayment strategies', [
      Text(
        'Current schedule · $highest monthly cycles and ${workMoney(scheduled)} in remaining interest.',
      ),
      TextField(
        decoration: InputDecoration(
          labelText: 'Extra each month',
          prefixText: '₹ ',
          hintText: '0.00',
          errorText: extra == null ? 'Enter up to two decimals' : null,
        ),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (text) => setState(() => value = text.trim()),
      ),
      if (extra != null)
        for (final strategy in Priority.values) _estimate(strategy, extra),
      const Text(
        'Estimates assume all plans start together. After each minimum payment, extra cash and released payments go to the priority debt. Monthly interest is rounded to the nearest paise. Comparing leaves your bills unchanged.',
      ),
    ]);
  }

  Widget _estimate(Priority strategy, int extra) {
    final title = strategy == Priority.avalanche
        ? 'Avalanche · highest rate'
        : 'Snowball · lowest balance';
    final result = comparePayoff(widget.debts, extra, strategy);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        Text(
          'Start with ${result.first}\n${result.months} months · ${workMoney(result.interest)} interest',
        ),
      ],
    );
  }
}

class _Reserve extends StatefulWidget {
  const _Reserve(this.data);
  final FinancialSnapshot data;
  @override
  State<_Reserve> createState() => _ReserveState();
}

class _ReserveState extends State<_Reserve> {
  static const name = 'Emergency fund';
  int months = 3;
  String input = '';
  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final goal = data.plan.goals
        .where(
          (g) =>
              !g.archived && g.name.trim().toLowerCase() == name.toLowerCase(),
        )
        .firstOrNull;
    final monthly = parseAmount(input);
    MonetaryAmount? target;
    if (monthly != null && monthly.minor <= 999999999999 ~/ months) {
      target = emergencyTarget(monthly, months);
    }
    final proposed = target;
    return _Page(data, [
      if (goal != null)
        _Section('Emergency fund', [
          LinearProgressIndicator(
            value: goal.progress,
            semanticsLabel: 'Emergency savings',
          ),
          Text(
            '${formatRupees(goal.saved)} of ${formatRupees(goal.target)} set aside',
          ),
          if (goal.remaining.minor == 0)
            const Text('Target reached.')
          else ...[
            Text(
              '${formatRupees(goalPace(goal, DateTime.now()))} per month to reach the target by ${localDate(goal.deadline)}.',
            ),
            FilledButton(
              onPressed: () => editRecord(
                context,
                'Contribute to emergency fund',
                (f) => [
                  Text('Remaining target · ${formatRupees(goal.remaining)}'),
                  f.amount('Contribution'),
                ],
                (repo, f) => repo.contribute(goal.id, f.money('Contribution')),
                success: 'Contribution saved',
              ),
              child: const Text('Set aside money'),
            ),
          ],
          const Text(
            'This reserve is shared with Savings goals. Archive it there to release the money.',
          ),
        ]),
      _Section('Plan a reserve', [
        const Text(
          'Estimate monthly essentials including housing, food and required payments. Only money you set aside reduces available cash.',
        ),
        TextField(
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Monthly essentials',
            prefixText: '₹ ',
            errorText: input.isNotEmpty && proposed == null
                ? 'Check amount and decimal places'
                : null,
          ),
          onChanged: (v) => setState(() => input = v.trim()),
        ),
        DropdownButtonFormField<int>(
          initialValue: months,
          decoration: const InputDecoration(labelText: 'Months of cover'),
          items: [
            for (var m = 1; m <= 12; m++)
              DropdownMenuItem(value: m, child: Text('$m')),
          ],
          onChanged: (v) => setState(() => months = v!),
        ),
        if (proposed != null) Text('Target · ${formatRupees(proposed)}'),
        if (proposed != null &&
            goal != null &&
            proposed.minor < goal.saved.minor)
          const Text('Your savings already exceed this target.')
        else
          FilledButton(
            onPressed: proposed == null
                ? null
                : () => editRecord(
                    context,
                    'Emergency fund target',
                    (f) => [
                      Text(
                        '${formatRupees(proposed)} for $months months of essentials.',
                      ),
                      f.date(
                        'Target date',
                        goal?.deadline ??
                            DateTime.now().add(const Duration(days: 365)),
                      ),
                    ],
                    (repo, f) => repo.saveGoal(
                      SavingsGoal(
                        goal?.id ?? newId(),
                        name,
                        proposed,
                        f.dates['Target date']!,
                        saved: goal?.saved,
                      ),
                    ),
                    success: 'Emergency fund target saved',
                  ),
            child: Text(
              goal == null ? 'Create emergency fund' : 'Update target',
            ),
          ),
      ]),
    ]);
  }
}
