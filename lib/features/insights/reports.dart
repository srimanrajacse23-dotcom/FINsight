import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../finance/domain/centre.dart';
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
        ],
        if (error != null)
          Text(error!, style: const TextStyle(color: AppColors.expense)),
        for (final r in reports) _ReportCard(r, expanded: comparison == null),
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
