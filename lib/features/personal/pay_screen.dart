import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_typography.dart';
import '../../finance/domain/ledger.dart';
import '../../finance/domain/money.dart';
import '../../finance/domain/planning.dart';
import '../../finance/state/finance.dart';
import '../../shared/widgets/financial_view.dart';
import '../../shared/widgets/finsight_section_card.dart';
import 'plan/editor.dart';
import 'transaction_dialog.dart';

const _recipients = ['Garden Cafe', 'City Market', 'Demo recipient'];

Future<void> paymentFlow(
  BuildContext origin,
  FinancialSnapshot data, {
  BillOccurrence? bill,
  Payment? pending,
  String? recipient,
}) async {
  final context = Navigator.of(origin).context;
  final id = pending?.id ?? 'pay-${newId()}';
  Payment? payment = pending;
  if (payment == null) {
    final submitted = await editRecord(
      context,
      bill == null ? 'Simulate payment' : 'Pay ${bill.name}',
      (f) => [
        const Text("Simulation only · No real money moves"),
        f.choice('Source', data.balances.keys),
        if (bill == null) ...[
          f.choice('Recipient', _recipients, initial: recipient),
          f.amount('Amount'),
          f.text('Description'),
        ] else
          Text('${formatRupees(bill.amount)} · due ${localDate(bill.due)}'),
      ],
      (repo, f) async {
        final proposed = Payment(
          id,
          f['Source'],
          bill?.name ?? f['Recipient'],
          bill?.name ?? f['Description'],
          bill?.amount ?? f.money('Amount'),
          DateTime.now().toUtc(),
          billId: bill?.id,
        );
        await repo.review(proposed);
        payment = proposed;
      },
      action: 'Review payment',
    );
    if (!submitted || !context.mounted) return;
  }
  final p = payment!;
  final decision = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: const Text('Review simulation'),
      content: Text(
        '${formatRupees(p.amount)} to ${p.recipient}\nFrom ${accountName(p.account)} · ${formatRupees(data.balances[p.account]!)} available\n${p.description}\n\nNo real money moves. Dismiss to keep pending.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Cancel payment'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Confirm simulation'),
        ),
      ],
    ),
  );
  if (!context.mounted || decision == null) return;
  final container = ProviderScope.containerOf(context, listen: false);
  String result;
  try {
    await container
        .read(transactionCommandsProvider)
        .submit((repo) => repo.resolve(id, cancel: !decision));
    final updated = await container.read(snapshotProvider.future);
    final status = updated.plan.payments.singleWhere((v) => v.id == id).status;
    result = status == PaymentStatus.failed
        ? 'Failed · insufficient funds in ${p.account}'
        : accountName(status.name);
  } catch (_) {
    result = 'Could not confirm. Check payment history before retrying.';
  }
  if (context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(result),
        content: Text(
          '${formatRupees(p.amount)} · ${p.recipient}\nSimulation only',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

class PayScreen extends ConsumerWidget {
  const PayScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => FinancialView(
    builder: (data, demo) {
      final payments = data.plan.payments;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                const Text('Simulated payments', style: AppTypography.headline),
                const Text("Simulation only · No real money moves"),
                const Text('Send money to', style: AppTypography.title),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final name in _recipients)
                      Expanded(
                        child: TextButton(
                          onPressed: () =>
                              paymentFlow(context, data, recipient: name),
                          child: Column(
                            spacing: 8,
                            children: [
                              CircleAvatar(radius: 24, child: Text(name[0])),
                              Text(name, textAlign: TextAlign.center),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                FinsightSectionCard(
                  title: 'Available by account',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      for (final a in data.balances.entries)
                        Text(
                          '${accountName(a.key)} · ${formatRupees(a.value)}',
                          style: AppTypography.subtitle,
                        ),
                      FilledButton.icon(
                        onPressed: () => paymentFlow(context, data),
                        icon: const Icon(Icons.north_east),
                        label: const Text('New simulation'),
                      ),
                    ],
                  ),
                ),
                FinsightSectionCard(
                  title: 'Upcoming bills',
                  child: Column(
                    children: [
                      if (data.upcoming.isEmpty) const Text('No unpaid bills'),
                      for (final bill in data.upcoming)
                        billRow(context, data, bill),
                    ],
                  ),
                ),
                FinsightSectionCard(
                  title: 'Payment history',
                  child: Column(
                    children: [
                      if (payments.isEmpty)
                        const Text('Your simulated payments will appear here.'),
                      for (final p in payments)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${p.recipient} · ${formatRupees(p.amount)}',
                          ),
                          subtitle: Text(
                            '${p.description}\n${accountName(p.status.name)} · ${p.account} · ${localDate(p.date)}',
                          ),
                          trailing: p.status == PaymentStatus.pending
                              ? TextButton(
                                  onPressed: () =>
                                      paymentFlow(context, data, pending: p),
                                  child: const Text('Review'),
                                )
                              : null,
                          onTap: p.status == PaymentStatus.successful
                              ? () async {
                                  final id = p.entryId ?? p.id;
                                  try {
                                    final row = data.summary == null
                                        ? data.history.singleWhere(
                                            (t) => t.id == id,
                                          )
                                        : await ref
                                              .read(financeRepositoryProvider)
                                              .transaction(id);
                                    if (context.mounted) {
                                      await openTransaction(
                                        context,
                                        data,
                                        row.type,
                                        record: row,
                                      );
                                    }
                                  } catch (_) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Cannot load payment details. Try again.',
                                              ),
                                            ),
                                          );
                                    }
                                  }
                                }
                              : null,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Widget billRow(BuildContext context, FinancialSnapshot data, BillOccurrence b) {
  final pending = data.plan.payments
      .where((p) => p.billId == b.id && p.status == PaymentStatus.pending)
      .firstOrNull;
  return ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text('${b.name} · ${formatRupees(b.amount)}'),
    subtitle: Text('${localDate(b.due)} · ${b.frequency.name}'),
    trailing: TextButton(
      onPressed: () => paymentFlow(context, data, bill: b, pending: pending),
      child: Text(pending == null ? 'Pay' : 'Review'),
    ),
  );
}
