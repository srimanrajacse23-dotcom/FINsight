import "../personal/transaction_dialog.dart";

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/state/planner.dart';
import '../../finance/domain/work.dart';
import '../../finance/domain/planning.dart';
import '../../finance/domain/ledger.dart';
import '../personal/plan/editor.dart';
import '../personal/pay_screen.dart';
import '../../finance/state/finance.dart';
import '../../finance/domain/repositories.dart';
import '../../shared/widgets/financial_view.dart';

class CalendarLink extends StatelessWidget {
  const CalendarLink({super.key});
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    icon: const Icon(Icons.event_note),
    label: const Text('Calendar & paused bills'),
    onPressed: () => openCalendar(context),
  );
}

void openCalendar(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => Scaffold(
      appBar: AppBar(title: const Text('Bill calendar')),
      body: FinancialView(builder: (data, _) => _Agenda(data)),
    ),
  ),
);

class _Agenda extends ConsumerWidget {
  const _Agenda(this.data);
  final FinancialSnapshot data;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(calendarProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(calendarProvider),
              child: const Text('Retry calendar'),
            ),
          ),
          data: (rows) {
            final today = DateUtils.dateOnly(DateTime.now());
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: rows.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text(
                          rows.isEmpty ? 'No active or paused bills.' : 'Next due date per schedule. Paused bills keep their original dates and do not reduce available funds.',
                        ),
                      );
                    }
                    final r = rows[i - 1];
                    final month = MaterialLocalizations.of(context)
                        .formatMonthYear(r.due);
                    Future<void> change(String action) async {
                      final message = switch (action) {
                        'pause' =>
                          'Exclude this bill from reserves until resumed.',
                        'resume' => 'Restore this bill and its due date to your commitments.',
                        'skip' =>
                          'Skip this occurrence and keep the next cycle.',
                        _ => 'End this schedule. Existing payment records stay in history.',
                      };
                      await editRecord(
                        context,
                        '${accountName(action)} ${r.name}?',
                        (_) => [Text(message)],
                        (_, _) =>
                            ref.read(plannerProvider).schedule(r.id, action),
                        action: accountName(action),
                        success: 'Schedule updated',
                      );
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (i == 1 ||
                            !DateUtils.isSameMonth(rows[i - 2].due, r.due))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Text(
                              month,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                        Card(
                          child: ExpansionTile(
                            title: Text('${r.name} · ${workMoney(r.amount)}'),
                            subtitle: Text(
                              '${localDate(r.due)} · ${r.paused
                                  ? "Paused"
                                  : r.due.isBefore(today)
                                  ? "Overdue"
                                  : r.frequency}',
                            ),
                            children: [
                              Wrap(
                                spacing: 9,
                                children: [
                                  if (!r.paused)
                                    TextButton(
                                      onPressed: () async {
                                        try {
                                          final repo = ref.read(
                                            financeRepositoryProvider,
                                          ) as PaymentHistoryRepository;
                                          final start =
                                              ((i - 1) -
                                                  rows
                                                      .take(i - 1)
                                                      .where((b) => b.paused)
                                                      .length) ~/
                                              10 *
                                              10;
                                          final page = await repo.schedulePage(
                                            data.scheduleSummary!.version,
                                            start,
                                          );
                                          final b = page.firstWhere(
                                            (b) => b.id == r.id,
                                          );
                                          final review = b.pendingId == null
                                              ? null
                                              : await repo.paymentDetails(
                                                  b.pendingId!,
                                                );
                                          if (!context.mounted) return;
                                          if (review != null &&
                                              (review.status !=
                                                      PaymentStatus.pending ||
                                                  review.billId != b.id)) {
                                            throw StateError('Changed');
                                          }
                                          await paymentFlow(
                                            context,
                                            data,
                                            bill: b,
                                            pending: review,
                                          );
                                        } catch (_) {
                                          if (context.mounted) {
                                            ref.invalidate(snapshotProvider);
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'Could not open bill. Refreshing records.',
                                                    ),
                                                  ),
                                                );
                                          }
                                        }
                                      },
                                      child: const Text('Review payment'),
                                    ),
                                  for (final action
                                      in r.paused
                                          ? ['resume']
                                          : [
                                              'pause',
                                              if (r.frequency != 'once') 'skip',
                                              'end',
                                            ])
                                    TextButton(
                                      onPressed: () => change(action),
                                      child: Text(accountName(action)),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        );
  }
}
