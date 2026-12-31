import '../../finance/domain/scenarios.dart';
import '../../app/preferences.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../finance/domain/centre.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/work.dart';
import '../../finance/state/centre.dart';
import '../../shared/widgets/finsight_section_card.dart';
import '../business/print_stub.dart'
    if (dart.library.js_interop) '../business/print_web.dart';

class ReportsPanel extends ConsumerStatefulWidget {
  const ReportsPanel(this.report, {super.key});
  final ProfileReport report;
  @override
  ConsumerState<ReportsPanel> createState() => _ReportsState();
}

class _ReportsState extends ConsumerState<ReportsPanel> {
  List<ProfileReport>? comparison;
  bool busy = false;
  String? error;

  Future<void> compare() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final rows = await ref.read(centreRepository).compare();
      if (mounted) setState(() => comparison = rows);
    } catch (_) {
      if (mounted) setState(() => error = 'Comparison unavailable. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reports = comparison ?? [widget.report];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text('Cash flow', style: AppTypography.headline.onSurface(context)),
        const Text(
          'Track money in and out by calendar month. Amounts are in INR.',
        ),
        if (comparison == null)
          FilledButton.tonalIcon(
            onPressed: busy ? null : compare,
            icon: const Icon(Icons.compare_arrows),
            label: const Text('Compare all four of my profiles'),
          )
        else ...[
          const Text(
            'Each profile is shown separately. The same payment may appear in two profiles.',
          ),
          OutlinedButton(
            onPressed: () => setState(() => comparison = null),
            child: Text('Show only ${widget.report.profile.title}'),
          ),
          ForecastPanel(reports),
        ],
        if (error != null)
          Text(error!, style: const TextStyle(color: AppColors.expense)),
        for (final r in reports) _ReportCard(r, expanded: comparison == null),
        if (comparison == null)
          ScenarioExplorer(widget.report, key: ValueKey(widget.report.profile)),
        if (canPrint)
          OutlinedButton.icon(
            icon: const Icon(Icons.print_outlined),
            label: const Text('Print cash flow report'),
            onPressed: () => printSheet('Monthly cash flow · INR', [
              for (final r in reports) ...[
                r.profile.title,
                for (final m in r.months)
                  '${m.month}   In ${workMoney(m.incoming)}   Out ${workMoney(m.outgoing)}   Net ${workMoney(m.net)}',
                _forecast(r),
              ],
            ]),
          ),
      ],
    );
  }
}

String _forecast(ProfileReport r) {
  final income = r.forecastIncome, expenses = r.forecastExpenses;
  if (income == null || expenses == null) {
    return 'Next month’s estimate needs activity in each of the three previous full months.';
  }
  return 'Next month · ${workMoney(income)} in and ${workMoney(expenses)} out, based on the average of the last three full months.';
}

class _ReportCard extends StatelessWidget {
  const _ReportCard(this.report, {required this.expanded});
  final ProfileReport report;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final m = report.months.first;
    return FinsightSectionCard(
      title: '${report.profile.title} · ${m.month}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          const Text('Net so far'),
          Text(
            workMoney(m.net),
            style: AppTypography.headline
                .onSurface(context)
                .copyWith(
                  color: m.net < 0 ? AppColors.expense : AppColors.forest,
                ),
          ),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              Text('In   ${workMoney(m.incoming)}'),
              Text('Out   ${workMoney(m.outgoing)}'),
            ],
          ),
          const Divider(height: 1),
          Text(_forecast(report)),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            initiallyExpanded: expanded,
            title: const Text('Previous months'),
            children: [
              for (final row in report.months.skip(1))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${row.month}   ·   Net ${workMoney(row.net)}'),
                  subtitle: Text(
                    'In ${workMoney(row.incoming)}   ·   Out ${workMoney(row.outgoing)}',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class ScenarioExplorer extends StatefulWidget {
  const ScenarioExplorer(this.report, {super.key});
  final ProfileReport report;
  @override
  State<ScenarioExplorer> createState() => _ScenarioExplorerState();
}

class _ScenarioExplorerState extends State<ScenarioExplorer> {
  int income = 0, cost = 0;
  Widget control(String label, int value, ValueChanged<int> update) => Column(
    children: [
      Text('$label  ${value > 0 ? "+" : ""}$value%'),
      Slider(
        min: -20,
        max: 20,
        divisions: 8,
        value: value.toDouble(),
        label: '$value%',
        onChanged: (n) => setState(() => update(n.round())),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final s = Scenario.from(widget.report.months);
    if (s == null) return const SizedBox.shrink();
    final net = s.net(income, cost);
    return Card(
      child: ExpansionTile(
        title: const Text('Cash flow scenarios'),
        subtitle: Text('Next month · ${workMoney(net)} net'),
        childrenPadding: const EdgeInsets.all(16),
        children: [
          Text(
            '${s.method.label} estimate using the last three completed months. Changes here only affect this preview.',
          ),
          if (s.count > 0)
            Text(
              'Net after a shortfall equal to the past average error · ${workMoney(net - s.errors[s.method]!)}. This stress test uses past errors.',
            ),
          const SizedBox(height: 16),
          control('Money in', income, (n) => income = n),
          control('Money out', cost, (n) => cost = n),
          Text(
            'Three months at this pace · ${workMoney(3 * net)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          TextButton(
            onPressed: () => setState(() {
              income = cost = 0;
            }),
            child: const Text('Reset changes'),
          ),
          const Divider(),
          if (s.count == 0)
            const Text('Using the mean until more history is available.')
          else ...[
            Text(
              'Average absolute error in net cash flow across ${s.count} past month(s). Each estimate used only earlier months. A short history can be unreliable.',
            ),
            for (final e in s.errors.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(e.key.label),
                subtitle: Text(workMoney(e.value)),
                trailing: e.key == s.method
                    ? const Icon(
                        Icons.check_circle_outline,
                        semanticLabel: 'Selected',
                      )
                    : null,
              ),
          ],
        ],
      ),
    );
  }
}

class ForecastPanel extends StatefulWidget {
  const ForecastPanel(this.rows, {super.key});
  final List<ProfileReport> rows;
  @override
  State<ForecastPanel> createState() => _ForecastState();
}

class _ForecastState extends State<ForecastPanel> {
  int months = 3, decline = 0;
  final selected = ProfileType.values.toSet();
  @override
  Widget build(BuildContext context) {
    String t(String label) => labelFor(context, label);
    final result = combinedForecast(
      widget.rows.where((r) => selected.contains(r.profile)),
      months,
      decline,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                t('Combined cash forecast'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Text(
              t(
                'Monthly estimates held constant. Internal transfers may overlap.',
              ),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final r in widget.rows)
                  FilterChip(
                    label: Text(t(r.profile.title)),
                    selected: selected.contains(r.profile),
                    onSelected: (v) => setState(() {
                      if (v) {
                        selected.add(r.profile);
                      } else {
                        selected.remove(r.profile);
                      }
                    }),
                  ),
              ],
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final n in [1, 3, 6, 12])
                  ChoiceChip(
                    label: Text('$n ${t(n == 1 ? "month" : "months")}'),
                    selected: n == months,
                    onSelected: (_) => setState(() => months = n),
                  ),
              ],
            ),
            Text('${t("Income reduction")} · $decline%'),
            Semantics(
              label: t('Income reduction'),
              child: Slider(
                value: decline.toDouble(),
                max: 100,
                divisions: 20,
                semanticFormatterCallback: (v) => '${v.round()}%',
                onChanged: (v) => setState(() => decline = v.round()),
              ),
            ),
            for (final r in widget.rows)
              if (selected.contains(r.profile) &&
                  (r.forecastIncome == null || r.forecastExpenses == null))
                Text(
                  '${t("Excluded for missing history")} — ${t(r.profile.title)}',
                ),
            if (result == null)
              Text(t('No usable forecast for this selection'))
            else
              Semantics(
                liveRegion: true,
                child: Text(
                  '${result.count} · ${t("Profiles included")}\n${t("Income")}  ${workMoney(result.income)}\n${t("Expenses")}  ${workMoney(result.expenses)}\n${t("Projected net")}  ${workMoney(result.net)}',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
