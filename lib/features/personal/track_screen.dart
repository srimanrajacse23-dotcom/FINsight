import 'continuity.dart';
import '../../auth/session.dart';

import 'package:flutter/material.dart';

import '../../app/theme/app_typography.dart';
import '../../core/constants/app_spacing.dart';
import '../../finance/domain/insights.dart';
import '../../finance/domain/ledger.dart';
import '../../finance/domain/transactions.dart';
import '../../shared/widgets/financial_view.dart';
import 'transaction_dialog.dart';
import 'widgets/category_chart.dart';
import 'widgets/history_page.dart';
import 'widgets/recent_transactions.dart';

import 'reports.dart';
import 'statements.dart';

class TrackScreen extends StatefulWidget {
  const TrackScreen({super.key});
  @override
  State<TrackScreen> createState() => _TrackState();
}

class _TrackState extends State<TrackScreen> {
  final search = TextEditingController();
  String? type, category, account;
  DateTimeRange? range;
  bool oldest = false, expanded = false;
  int get count => [type, category, account, range].whereType<Object>().length;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void clear() => setState(() {
    search.clear();
    type = category = account = null;
    range = null;
    oldest = false;
  });

  Widget filter(
    String title,
    String? value,
    Iterable<String> values,
    ValueChanged<String?> update,
  ) => SizedBox(
    width: 180,
    child: DropdownButtonFormField<String>(
      key: ValueKey('$title-$value'),
      initialValue: value ?? '',
      isExpanded: true,
      decoration: InputDecoration(labelText: title, isDense: true),
      items: [
        const DropdownMenuItem(value: '', child: Text('All')),
        for (final v in values)
          DropdownMenuItem(
            value: v,
            child: Text(accountName(v), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => setState(() => update(v == '' ? null : v)),
    ),
  );

  Future<void> chooseRange() async {
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: range,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (mounted && picked != null) setState(() => range = picked);
  }

  @override
  Widget build(BuildContext context) => FinancialView(
    builder: (data, demo) {
      final end = range?.end;
      final query = TransactionQuery(
        search: search.text,
        type: type == null ? null : TransactionType.values.byName(type!),
        category: category,
        accountId: account,
        from: range?.start,
        until: end == null ? null : DateTime(end.year, end.month, end.day + 1),
        oldest: oldest,
      );
      final rows = query.apply(data.history);
      final categories = {
        ...transactionCategories.values.expand((v) => v),
        ...?data.summary?.categories,
        ...data.history.map((t) => t.category),
      }.toList()..sort();
      final dates = MaterialLocalizations.of(context);
      return SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.page),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Transactions',
                        style: AppTypography.headline.onSurface(context),
                      ),
                    ),
                    if (!demo) ImportButton(data),
                  ],
                ),
                if (demo)
                  Text(
                    demoNote,
                    style: AppTypography.caption.onSurface(context),
                  ),
                if (!demo) const ReportLink(),
                if (backendMode) DraftShelf(data),
                ExpansionTile(
                  leading: const Icon(Icons.donut_large_rounded),
                  title: const Text('Monthly spending'),
                  subtitle: Text(
                    dates.formatMonthYear(data.period.start.toLocal()),
                  ),
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  collapsedBackgroundColor: Theme.of(context)
                      .colorScheme
                      .surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  collapsedShape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  childrenPadding: const EdgeInsets.all(16),
                  children: [CategoryChart(Insights(data).categories)],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => openTransaction(
                        context,
                        data,
                        TransactionType.expense,
                      ),
                      icon: const Icon(Icons.add),
                      label: const Text('Add Expense'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => openTransaction(
                        context,
                        data,
                        TransactionType.income,
                      ),
                      icon: const Icon(Icons.add),
                      label: const Text('Add Income'),
                    ),
                  ],
                ),
                TextField(
                  controller: search,
                  maxLength: 200,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: 'Search transactions',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () => setState(search.clear),
                            icon: const Icon(Icons.close),
                          ),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilterChip(
                      selected: expanded,
                      avatar: const Icon(Icons.tune, size: 18),
                      label: Text(count == 0 ? 'Filters' : 'Filters ($count)'),
                      onSelected: (v) => setState(() => expanded = v),
                    ),
                    TextButton.icon(
                      onPressed: () => setState(() => oldest = !oldest),
                      icon: const Icon(Icons.swap_vert),
                      label: Text(oldest ? 'Oldest first' : 'Newest first'),
                    ),
                    if (count > 0 || search.text.isNotEmpty || oldest)
                      TextButton(
                        onPressed: clear,
                        child: const Text('Clear filters'),
                      ),
                  ],
                ),
                if (expanded)
                  Wrap(
                    spacing: 10,
                    runSpacing: 12,
                    children: [
                      filter(
                        'Type',
                        type,
                        TransactionType.values.map((t) => t.name),
                        (v) => type = v,
                      ),
                      filter(
                        'Category',
                        category,
                        categories,
                        (v) => category = v,
                      ),
                      filter(
                        'Account',
                        account,
                        data.balances.keys,
                        (v) => account = v,
                      ),
                      OutlinedButton.icon(
                        onPressed: chooseRange,
                        icon: const Icon(Icons.date_range),
                        label: Text(
                          range == null
                              ? 'Date range'
                              : '${dates.formatShortDate(range!.start)} – ${dates.formatShortDate(range!.end)}',
                        ),
                      ),
                    ],
                  ),
                if (data.summary case final summary?)
                  HistoryPage(
                    query: query,
                    summary: summary,
                    onTap: (t) =>
                        openTransaction(context, data, t.type, record: t),
                  )
                else if (rows.isEmpty)
                  const Center(child: Text('No matching transactions'))
                else
                  RecentTransactions(
                    title: 'History · ${rows.length}',
                    transactions: rows,
                    onTransactionTap: (t) =>
                        openTransaction(context, data, t.type, record: t),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
