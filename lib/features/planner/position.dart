import '../../shared/widgets/fin_feedback.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/domain/money.dart';
import '../../finance/domain/work.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/repositories.dart';
import '../../finance/state/planner.dart';
import '../../finance/state/finance.dart';
import '../../shared/widgets/financial_view.dart';
import '../../shared/widgets/dashboard_design.dart';
import '../personal/plan/editor.dart';

class PositionScreen extends ConsumerWidget {
  const PositionScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = bookProvider(ProfileType.personal);
    return Scaffold(
      appBar: AppBar(title: const Text('Net worth')),
      body: FinancialView(
        builder: (contextData, _) {
          final cash = contextData.totalBalance.minor;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ref
                  .watch(provider)
                  .when(
                    loading: () => const CircularProgressIndicator(),
                    error: (_, _) => TextButton(
                      onPressed: () => ref.invalidate(provider),
                      child: const Text('Retry'),
                    ),
                    data: (book) {
                      final last = book.worth.firstOrNull;
                      final other = last?.assets ?? 0, loans = last?.debts ?? 0;
                      return ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          DashboardBanner(
                            workMoney(cash + other - loans),
                            'Ledger cash · ${workMoney(cash)}\nOther assets · ${workMoney(other)}\nLiabilities · ${workMoney(loans)}',
                          ),
                          const SizedBox(height: 16),
                          Text(
                            last == null
                                ? 'Cash only. Add other assets and debts for an estimate.'
                                : 'Current cash plus the asset and debt figures recorded on ${last.day}.',
                          ),
                          const Text(
                            'Goal savings are already included in cash. Virtual trades are excluded.',
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () {
                              final key = 'worth${newId()}';
                              editRecord(
                                context,
                                'Save net worth snapshot',
                                (f) => [
                                  Text(
                                    'Recorded cash · ${workMoney(cash)}. Enter totals, excluding these accounts. Leave blank for zero.',
                                  ),
                                  f.amount(
                                    'Other assets',
                                    other == 0 ? null : MonetaryAmount(other),
                                    true,
                                  ),
                                  f.amount(
                                    'Debts',
                                    loans == 0 ? null : MonetaryAmount(loans),
                                    true,
                                  ),
                                ],
                                (_, f) async {
                                  int read(String k) =>
                                      f[k].isEmpty ? 0 : f.money(k).minor;
                                  await ref
                                      .read(plannerProvider)
                                      .record(
                                        ProfileType.personal,
                                        key,
                                        'worth',
                                        assets: read('Other assets'),
                                        debts: read('Debts'),
                                        cash: cash,
                                      );
                                  if (context.mounted) ref.invalidate(provider);
                                },
                              );
                            },
                            child: const Text('Record assets and debts'),
                          ),
                          if (book.worth.isNotEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Text('Latest 24 snapshots'),
                            ),
                          for (final r in book.worth)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                '${r.day} · ${workMoney(r.cash + r.assets - r.debts)}',
                              ),
                              subtitle: Text(
                                'Cash ${workMoney(r.cash)} · Other ${workMoney(r.assets)} · Debt ${workMoney(r.debts)}',
                              ),
                            ),
                        ],
                      );
                    },
                  ),
            ),
          );
        },
      ),
    );
  }
}

Future<void> compareStatement(BuildContext context, String account) async {
  final repo = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(financeRepositoryProvider) as StatementRepository;
  var date = DateUtils.dateOnly(DateTime.now());
  String input = '';
  String? notice;
  bool loading = false;
  await showDialog<void>(
    context: context,
    animationStyle: finModalMotion(context),
    builder: (dialog) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        scrollable: true,
        title: Text('Check $account'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            const Text(
              'Compare with a statement as of the end of the selected day in India. Includes the opening balance. No entries will change.',
            ),
            OutlinedButton(
              onPressed: loading
                  ? null
                  : () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: date,
                        firstDate: DateTime(1900),
                        lastDate: DateTime.now(),
                      );
                      if (d != null && context.mounted) {
                        set(() {
                          date = d;
                          notice = null;
                        });
                      }
                    },
              child: Text(localDate(date)),
            ),
            TextField(
              enabled: !loading,
              decoration: const InputDecoration(
                labelText: 'Statement balance (₹)',
              ),
              onChanged: (v) => set(() {
                input = v.trim();
                notice = null;
              }),
            ),
            if (notice != null)
              Semantics(liveRegion: true, child: Text(notice!)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: loading
                ? null
                : () async {
                    final unsigned = input.startsWith('-')
                        ? input.substring(1)
                        : input;
                    final amount =
                        RegExp(r'^0(?:\.0{1,2})?$').hasMatch(unsigned)
                        ? 0
                        : parseAmount(unsigned)?.minor;
                    if (amount == null) {
                      set(
                        () => notice =
                            'Use a valid balance with up to two decimals.',
                      );
                      return;
                    }
                    set(() => loading = true);
                    try {
                      final closing = await repo.closingBalance(
                        account,
                        localDate(date),
                      );
                      final gap =
                          (input.startsWith('-') ? -amount : amount) - closing;
                      notice = gap == 0
                          ? 'Balances match · ${workMoney(closing)}'
                          : 'Ledger · ${workMoney(closing)}\nStatement minus ledger · ${workMoney(gap)}';
                    } catch (_) {
                      notice = 'Unable to compare. Check the date and retry.';
                    } finally {
                      if (context.mounted) set(() => loading = false);
                    }
                  },
            child: Text(loading ? 'Checking…' : 'Compare'),
          ),
        ],
      ),
    ),
  );
}
