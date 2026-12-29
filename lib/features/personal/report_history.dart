import '../../shared/widgets/fin_feedback.dart';

import 'package:flutter/material.dart';

import 'statements.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/data/intelligence.dart';
import '../../finance/state/intelligence.dart';
import '../../shared/widgets/finsight_section_card.dart';

class ReportHistory extends ConsumerStatefulWidget {
  const ReportHistory({super.key, this.report, this.initialCategory});
  final String? initialCategory;
  final Report? report;
  @override
  ConsumerState<ReportHistory> createState() => _HistoryState();
}

class _HistoryState extends ConsumerState<ReportHistory> {
  int index = 0;
  late String? category = widget.initialCategory;
  bool busy = false;
  String? notice;
  Future<void> remove(String day, {bool before = false}) async {
    final target = before
        ? 'all snapshots before $day'
        : 'the snapshot for $day';
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (context) => AlertDialog(
        title: const Text('Delete saved history?'),
        content: Text(
          'Permanently delete $target? This removes saved scores and forecasts. Ledger transactions stay unchanged.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || busy) return;
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      final count = await ref
          .read(intelligenceProvider)
          .removeHistory(day, before);
      if (!mounted) return;
      ref.invalidate(reportPageProvider);
      setState(() {
        index = 0;
        notice = 'Snapshots deleted · $count';
      });
    } catch (_) {
      if (mounted) {
        setState(() => notice = 'Could not delete history. Please retry.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> capture() async {
    if (busy) return;
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      final created = await ref.read(intelligenceProvider).capture();
      if (!mounted) return;
      ref.invalidate(reportPageProvider);
      setState(() {
        index = 0;
        notice = created
            ? 'Saved today’s snapshot.'
            : 'Today’s first snapshot is already saved.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => notice = 'Could not save. Check your connection and make sure a score or forecast is available.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final provider = reportPageProvider((
      range: report?.dates,
      category: category,
      index: index,
    ));
    final page = ref.watch(provider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          report == null ? 'Forecast & score history' : 'Transactions',
          style: const TextStyle(fontSize: 18),
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              key: ValueKey((category, index)),
              padding: const EdgeInsets.all(16),
              children: [
                if (report == null) ...[
                  const Text(
                    'Save today’s illustrative score and spending outlook once a day. After month-end, actuals reflect posted expenses, refunds and later edits.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: busy ? null : capture,
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: Text(busy ? 'Saving…' : 'Save today’s snapshot'),
                  ),
                  if (notice != null)
                    Semantics(liveRegion: true, child: Text(notice!)),
                ] else ...[
                  Text(report.range),
                  ExportButton(report, category: category),
                  DropdownButton<String>(
                    isExpanded: true,
                    value: category ?? '',
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('All categories'),
                      ),
                      for (final label in {
                        if (widget.initialCategory != null)
                          widget.initialCategory!,
                        ...report.series['Categories']!
                            .map((r) => r.label)
                            .where((s) => s.isNotEmpty),
                      })
                        DropdownMenuItem(
                          value: label,
                          child: Text(label, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      category = v == '' ? null : v;
                      index = 0;
                    }),
                  ),
                ],
                const SizedBox(height: 16),
                page.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => TextButton(
                    onPressed: () => ref.invalidate(provider),
                    child: const Text('Unable to load · Retry'),
                  ),
                  data: (p) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      if (p.performance != null)
                        FinsightSectionCard(
                          title: 'Saved forecast accuracy',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 10,
                            children: [
                              Text(p.performance!),
                              if (p.months.isNotEmpty)
                                ExpansionTile(
                                  tilePadding: EdgeInsets.zero,
                                  title: const Text('Monthly errors'),
                                  children: [
                                    const Text(
                                      'First saved forecast per month. Positive error means spending was overestimated. Fewer months give weaker evidence.',
                                    ),
                                    for (final line in p.months)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 8,
                                        ),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(line),
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      if (report == null && p.cutoff != null)
                        ExpansionTile(
                          title: const Text('Manage saved history'),
                          children: [
                            const Text(
                              'Snapshots stay saved until you delete them. The accuracy summary covers the last 12 closed months.',
                            ),
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => remove(p.cutoff!, before: true),
                              child: Text(
                                'Delete snapshots before ${p.cutoff}',
                              ),
                            ),
                          ],
                        ),
                      if (p.items.isEmpty)
                        Text(
                          report == null
                              ? 'No snapshots saved yet.'
                              : 'No matching entries.',
                        ),
                      for (final (i, (title, detail)) in p.items.indexed)
                        FinsightSectionCard(
                          title: title,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(detail),
                              if (report == null)
                                TextButton.icon(
                                  onPressed: busy
                                      ? null
                                      : () => remove(p.days[i]),
                                  icon: const Icon(Icons.delete_outline),
                                  label: const Text('Delete snapshot'),
                                ),
                            ],
                          ),
                        ),
                      if (index > 0 || p.more)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton(
                              tooltip: 'Previous page',
                              onPressed: index > 0
                                  ? () => setState(() => index--)
                                  : null,
                              icon: const Icon(Icons.chevron_left),
                            ),
                            Text('Page ${index + 1}'),
                            IconButton(
                              tooltip: 'Next page',
                              onPressed: p.more
                                  ? () => setState(() => index++)
                                  : null,
                              icon: const Icon(Icons.chevron_right),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
