import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../finance/data/intelligence.dart';
import '../../finance/state/intelligence.dart';
import '../../shared/widgets/dashboard_design.dart';
import '../../shared/widgets/finsight_section_card.dart';
import 'widgets/category_chart.dart';

class ReportLink extends StatelessWidget {
  const ReportLink({super.key});
  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    onPressed: () => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const ReportsScreen())),
    icon: const Icon(Icons.insights),
    label: const Text('Reports & analytics'),
  );
}

class ReportView extends ConsumerWidget {
  const ReportView(this.content, {this.filter = 'month', super.key});
  final String filter;
  final Widget Function(Report) content;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = reportProvider(filter);
    final state = ref.watch(provider);
    return state.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: false,
      data: (report) => Stack(
        children: [
          content(report),
          if (state.isRefreshing)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(),
            ),
        ],
      ),
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => TextButton(
        onPressed: () => ref.invalidate(provider),
        child: const Text('Report unavailable · Retry'),
      ),
    );
  }
}

class Health extends StatelessWidget {
  const Health(this.report, {super.key});
  final Report report;
  @override
  Widget build(BuildContext context) => FinsightSectionCard(
    child: ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('Financial health', style: AppTypography.title),
      subtitle: const Text('Illustrative · See factors'),
      leading: SizedBox.square(
        dimension: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: (report.score ?? 0) / 100,
                backgroundColor: AppColors.mint,
                strokeCap: StrokeCap.round,
              ),
            ),
            Text('${report.score ?? '—'}', style: AppTypography.title),
          ],
        ),
      ),
      children: [
        if (report.score == null)
          const Text('Add financial records to establish a baseline.'),
        for (final text in report.factors)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(text, style: AppTypography.caption),
          ),
      ],
    ),
  );
}

class Highlights extends StatelessWidget {
  const Highlights({super.key, this.plan = false});
  final bool plan;
  @override
  Widget build(BuildContext context) => ReportView(
    (r) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (!plan) Health(r),
        const ReportLink(),
        FinsightSectionCard(
          color: AppColors.mint,
          title: 'Month-end outlook',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(
                r.forecast.isEmpty
                    ? 'Need three prior months with spending.'
                    : 'Estimated expenses · ${r.estimate}',
              ),
              if (r.findings.isNotEmpty)
                Text('${r.findings.first.title}\n${r.findings.first.text}'),
              if (plan)
                for (final item
                    in r.findings
                        .skip(1)
                        .where(
                          (i) =>
                              i.level != 'informational' ||
                              i.title == 'Savings opportunity',
                        ))
                  Text('${item.title} · ${item.text} ${item.action}'),
            ],
          ),
        ),
      ],
    ),
  );
}

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsState();
}

class _ReportsState extends ConsumerState<ReportsScreen> {
  String filter = 'month';
  Future<void> select(String key) async {
    if (key == 'custom') {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(1900),
        lastDate: DateTime.now(),
      );
      if (range == null || !mounted) return;
      if (range.duration.inDays >= 366) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select at most 366 days.')),
        );
        return;
      }
      String date(DateTime d) => d.toIso8601String().split('T').first;
      key = 'custom&start=${date(range.start)}&end=${date(range.end)}';
    }
    setState(() => filter = key);
  }

  Future<void> mark(Finding item, String action) async {
    try {
      await ref.read(intelligenceProvider).mark(item.id, action);
      if (mounted) ref.invalidate(reportProvider('month'));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update insight. Refresh and retry.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Reports & analytics'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: () => ref.invalidate(reportProvider(filter)),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final key in [
                      'week',
                      'month',
                      'quarter',
                      'year',
                      'custom',
                    ])
                      ChoiceChip(
                        showCheckmark: false,
                        label: Text(key[0].toUpperCase() + key.substring(1)),
                        selected: filter.startsWith(key),
                        onSelected: (_) => select(key),
                      ),
                  ],
                ),
                ReportView(
                  (r) => Column(
                    key: ValueKey(filter),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 14,
                    children: [
                      DashboardBanner(
                        'Net cash flow · ${r.net}',
                        '${r.range}\n${r.summary}',
                      ),
                      if (r.empty)
                        const Text(
                          'No posted income or spending for this period.',
                        ),
                      Text(r.prior, style: AppTypography.caption),
                      Bars(
                        'Income vs expenses',
                        r.series['Income vs expenses']!,
                      ),
                      if (r.distribution.isNotEmpty)
                        FinsightSectionCard(
                          title: 'Spending distribution',
                          child: Column(
                            spacing: 14,
                            children: [
                              CategoryChart(r.distribution),
                              Text(r.extremes),
                            ],
                          ),
                        ),
                      for (final label in [
                        'Categories',
                        'Merchants',
                        'Monthly cash flow',
                        'Daily spending',
                        'Largest purchases',
                        'Average spending',
                        'Spending mix',
                      ])
                        if (r.series[label]!.isNotEmpty)
                          Bars(label, r.series[label]!, key: ValueKey(label)),
                      if (r.allocation.isNotEmpty)
                        Metrics('Budget utilisation', r.allocation),
                      if (filter == 'month') ...[
                        Health(r),
                        Metrics(
                          'Month-end forecast',
                          r.forecast,
                          note: r.method,
                        ),
                        const Text(
                          'Insights & next steps',
                          style: AppTypography.title,
                        ),
                        if (r.findings.isEmpty)
                          const Text(
                            'No new insights with the available evidence.',
                          ),
                        for (final i in r.findings)
                          FinsightSectionCard(
                            title: i.title,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 8,
                              children: [
                                Text(
                                  '${i.level.toUpperCase()} · ${i.context}',
                                  style: AppTypography.caption,
                                ),
                                Text(i.text),
                                Text(i.action, style: AppTypography.subtitle),
                                Wrap(
                                  children: [
                                    TextButton(
                                      onPressed: i.saved
                                          ? null
                                          : () => mark(i, 'save'),
                                      child: Text(i.saved ? 'Saved' : 'Save'),
                                    ),
                                    TextButton(
                                      onPressed: () => mark(i, 'dismiss'),
                                      child: const Text('Dismiss'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                  filter: filter,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class Metrics extends StatelessWidget {
  const Metrics(this.title, this.values, {super.key, this.note});
  final String title;
  final Map<String, String> values;
  final String? note;
  @override
  Widget build(BuildContext context) => FinsightSectionCard(
    title: title,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        if (note != null) Text(note!),
        for (final e in values.entries)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.key, style: AppTypography.subtitle),
              Text(e.value),
            ],
          ),
      ],
    ),
  );
}

class Bars extends StatefulWidget {
  const Bars(this.title, this.rows, {super.key});
  final String title;
  final List<Reading> rows;
  @override
  State<Bars> createState() => _BarsState();
}

class _BarsState extends State<Bars> {
  int count = 5;
  @override
  Widget build(BuildContext context) {
    final peak = widget.rows.fold<int>(
      1,
      (p, r) => p > r.amount.abs() ? p : r.amount.abs(),
    );
    return FinsightSectionCard(
      title: widget.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          for (final row in widget.rows.take(count))
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 5,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 10,
                  children: [
                    Text(row.label, style: AppTypography.subtitle),
                    Text(rupees(row.amount), style: AppTypography.subtitle),
                  ],
                ),
                LinearProgressIndicator(
                  semanticsLabel: "${row.label} relative to largest magnitude",
                  value: row.amount.abs() / peak,
                  color: row.amount < 0
                      ? AppColors.expense
                      : AppColors.forestMid,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(8),
                  backgroundColor: AppColors.mint,
                ),
                if (row.detail.isNotEmpty)
                  Text(row.detail, style: AppTypography.caption),
              ],
            ),
          if (count < widget.rows.length)
            TextButton(
              onPressed: () => setState(() => count += 10),
              child: const Text('Show more'),
            ),
        ],
      ),
    );
  }
}
