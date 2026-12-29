import '../../../shared/widgets/fin_feedback.dart';
import "../../planner/position.dart";

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../finance/domain/ledger.dart';
import '../../../finance/domain/insights.dart';
import '../../../finance/domain/money.dart';
import '../../../shared/widgets/finsight_section_card.dart';
import '../transaction_dialog.dart';
import '../pay_screen.dart';
import 'transaction_tile.dart';
import 'history_page.dart';
import '../../../finance/domain/transactions.dart';

class Overview extends StatelessWidget {
  const Overview(this.data, this.insights, {super.key});
  final FinancialSnapshot data;
  final Insights insights;
  static void account(
    BuildContext context,
    FinancialSnapshot data,
    FinancialAccount a,
  ) {
    final rows = data.history
        .where((t) => t.accountId == a.id || t.destinationId == a.id)
        .toList();
    showDialog<void>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.all(12),
        scrollable: true,
        title: Text(
          '${accountName(a.id)} · ${formatRupees(data.balances[a.id]!)}',
        ),
        content: SizedBox(
          width: 500,
          child: data.summary != null
              ? HistoryPage(
                  query: TransactionQuery(accountId: a.id),
                  summary: data.summary!,
                  onTap: (row) {
                    Navigator.pop(c);
                    openTransaction(context, data, row.type, record: row);
                  },
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (rows.isEmpty) const Text('No transactions yet'),
                    for (final row in rows)
                      TransactionTile(
                        transaction: row,
                        onTap: () {
                          Navigator.pop(c);
                          openTransaction(context, data, row.type, record: row);
                        },
                      ),
                  ],
                ),
        ),
        actions: [
          if (data.scheduleSummary != null)
            TextButton(
              onPressed: () => compareStatement(c, a.id),
              child: const Text("Check statement"),
            ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final flow = data.cashflow;
    final values = [
      flow.income,
      flow.expenses,
      ...insights.monthly.whereType<MonetaryAmount>(),
    ];
    final peak = values.fold<int>(
      1,
      (m, v) => v.minor.abs() > m ? v.minor.abs() : m,
    );
    Widget bar(String label, MonetaryAmount? value, Color color) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label · ${value == null ? 'No entries' : formatRupees(value)}'),
        const SizedBox(height: 5),
        FinMeter(
          value: value == null ? 0 : value.minor.abs() / peak,
          borderRadius: BorderRadius.circular(6),
          minHeight: 7,
          color: color,
          backgroundColor: AppColors.mint,
          semanticsLabel: label,
        ),
      ],
    );
    return Column(
      spacing: 16,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FinsightSectionCard(
          title: 'Accounts',
          child: Column(
            children: [
              for (final a in data.accounts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${accountName(a.id)} · ${formatRupees(data.balances[a.id]!)}',
                  ),
                  subtitle: Text(
                    '${a.type == AccountType.bank ? 'Bank account' : 'Cash wallet'} · Active',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => account(context, data, a),
                ),
            ],
          ),
        ),
        FinsightSectionCard(
          title: 'Upcoming commitments',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${formatRupees(data.reserved)} reserved through month end'),
              ActiveBills(data),
            ],
          ),
        ),
        FinsightSectionCard(
          title: 'Monthly cash flow',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              bar('Income', flow.income, AppColors.positive),
              bar('Expenses', flow.expenses, AppColors.expense),
              const Divider(),
              const Text('Spending trend'),
              for (final (i, value) in insights.monthly.indexed)
                bar(
                  MaterialLocalizations.of(context).formatMonthYear(
                    DateTime(
                      insights.current.year,
                      insights.current.month - 3 + i,
                    ),
                  ),
                  value,
                  AppColors.forest,
                ),
            ],
          ),
        ),
        FinsightSectionCard(
          title: 'Financial highlights',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [for (final s in insights.insights) Text(s)],
          ),
        ),
      ],
    );
  }
}
