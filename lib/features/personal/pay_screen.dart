import '../../shared/widgets/fin_feedback.dart';
import '../payments/hub.dart';
import 'own_transfer.dart';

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
import 'widgets/payment_history.dart';
import '../../finance/domain/repositories.dart';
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
    animationStyle: finModalMotion(context),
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
    final status = updated.plan.paymentVersion == null
        ? updated.plan.payments.singleWhere((v) => v.id == id).status
        : (await (container.read(
            financeRepositoryProvider,
          ) as PaymentHistoryRepository).paymentDetails(id)).status;
    result = status == PaymentStatus.failed
        ? 'Failed · insufficient funds in ${p.account}'
        : accountName(status.name);
  } catch (_) {
    result = 'Could not confirm. Check payment history before retrying.';
  }
  if (context.mounted) {
    await showDialog<void>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (c) => AlertDialog(
        title: Text(result),
        content: Text(
          '${formatRupees(p.amount)} · ${p.recipient}\n${p.description}\nReference · ${p.id}\nSimulation only',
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
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Text(
                  'Simulated payments',
                  style: AppTypography.headline.onSurface(context),
                ),
                const Text("Simulation only · No real money moves"),
                if (!demo) ...[
                  PaymentHub((payment) async {
                    final current = await ref.read(snapshotProvider.future);
                    if (context.mounted) {
                      await paymentFlow(context, current, pending: payment);
                    }
                  }),
                  TransferBar(data),
                ],
                Text(
                  'Send money to',
                  style: AppTypography.title.onSurface(context),
                ),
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
                  title: demo ? 'Available by account' : 'Pay a recipient',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      if (demo)
                        for (final a in data.balances.entries)
                          Text(
                            '${accountName(a.key)} · ${formatRupees(a.value)}',
                            style: AppTypography.subtitle.onSurface(context),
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
                  child: ActiveBills(data),
                ),
                FinsightSectionCard(
                  title: 'Payment history',
                  child: PaymentHistory(
                    plan: data.plan,
                    tile: (p) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${p.recipient} · ${formatRupees(p.amount)}'),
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
                                  ScaffoldMessenger.of(context).showSnackBar(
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

class ActiveBills extends StatefulWidget {
  ActiveBills(this.data, {this.onEdit}) : super(key: ObjectKey(data));
  final FinancialSnapshot data;
  final ValueChanged<BillOccurrence>? onEdit;

  @override
  State<ActiveBills> createState() => _ActiveBillsState();
}

class _ActiveBillsState extends State<ActiveBills> {
  static const size = 10;
  int offset = 0;
  bool busy = false;
  List<BillOccurrence>? currentPage;
  Object get storageKey => (
    widget.data.profile.id,
    widget.onEdit != null,
    ModalRoute.of(context)?.settings.name,
    'billPage',
  );
  bool restored = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (restored) return;
    restored = true;
    final saved =
        PageStorage.maybeOf(context)?.readState(context, identifier: storageKey)
            as int? ??
        0;
    final total = widget.data.scheduleSummary?.total ?? bills.length;
    final start = saved.clamp(0, ((total - 1) ~/ size) * size);
    if (start > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) move(start);
      });
    }
  }

  void remember(int start) =>
      PageStorage.maybeOf(context)
          ?.writeState(context, start, identifier: storageKey);

  Future<void> move(int start) async {
    final summary = widget.data.scheduleSummary;
    if (summary == null || start == 0) {
      remember(start);
      setState(() {
        currentPage = null;
        offset = start;
      });
      return;
    }
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() => busy = true);
    try {
      final repository =
          container.read(financeRepositoryProvider) as PaymentHistoryRepository;
      final rows = await repository.schedulePage(summary.version, start);
      if (rows.length != (summary.total - start).clamp(0, size)) {
        throw StateError('Incomplete schedule');
      }
      if (mounted) {
        setState(() {
          remember(start);
          currentPage = rows;
          offset = start;
        });
      }
    } catch (_) {
      if (mounted) {
        remember(0);
        container.invalidate(snapshotProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not load bills. Refreshing the schedule.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  late final bills = widget.data.upcoming;

  Future<void> open(BillOccurrence bill, Payment? pending) async {
    if (busy) return;
    final id = bill.pendingId;
    if (id == null) {
      return paymentFlow(context, widget.data, bill: bill, pending: pending);
    }
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() => busy = true);
    try {
      final repository =
          container.read(financeRepositoryProvider) as PaymentHistoryRepository;
      final review = await repository.paymentDetails(id);
      if (!mounted) return;
      if (review.status != PaymentStatus.pending ||
          review.billId != bill.id ||
          review.amount != bill.amount) {
        container.invalidate(snapshotProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payment changed. Check the refreshed bill.'),
          ),
        );
        return;
      }
      setState(() => busy = false);
      await paymentFlow(context, widget.data, bill: bill, pending: review);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not load this review. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget item(BillOccurrence b) {
    final related = widget.data.plan.payments.where((p) => p.billId == b.id);
    final pending = related
        .where((p) => p.status == PaymentStatus.pending)
        .firstOrNull;
    final review = b.pendingId != null || pending != null;
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${b.name} · ${formatRupees(b.amount)}'),
          subtitle: Text('${localDate(b.due)} · ${b.frequency.name}'),
          trailing: TextButton(
            onPressed: busy ? null : () => open(b, pending),
            child: Text(review ? 'Review' : 'Pay'),
          ),
        ),
        if (widget.onEdit != null) ...[
          if (!review &&
              !related.any(
                (p) =>
                    p.status != PaymentStatus.failed &&
                    p.status != PaymentStatus.cancelled,
              ))
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => widget.onEdit!(b),
                child: Text('Edit ${b.name}'),
              ),
            ),
          const Divider(),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (bills.isEmpty) return const Text('No unpaid bills');
    final total = widget.data.scheduleSummary?.total ?? bills.length;
    final visible = currentPage ?? bills.skip(offset).take(size).toList();
    return Column(
      children: [
        if (total > size)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous bills',
                onPressed: busy || offset == 0
                    ? null
                    : () => move(offset - size),
                icon: const Icon(Icons.chevron_left),
              ),
              Text('${offset + 1}–${offset + visible.length} of $total'),
              IconButton(
                tooltip: 'Next bills',
                onPressed: busy || offset + size >= total
                    ? null
                    : () => move(offset + size),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        if (busy)
          const LinearProgressIndicator(semanticsLabel: 'Loading review'),
        for (final bill in visible) item(bill),
      ],
    );
  }
}
