import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../finance/domain/planning.dart';
import '../../../finance/domain/repositories.dart';
import '../../../finance/state/finance.dart';

/// Only the current page survives. A changed snapshot replaces the page state.
class PaymentHistory extends ConsumerStatefulWidget {
  PaymentHistory({
    required this.plan,
    required this.tile,
    this.billsOnly = false,
  }) : super(key: ValueKey((plan, billsOnly)));
  final PlanRecords plan;
  final bool billsOnly;
  final Widget Function(Payment) tile;

  @override
  ConsumerState<PaymentHistory> createState() => _PaymentHistoryState();
}

class _PaymentHistoryState extends ConsumerState<PaymentHistory> {
  int offset = 0;
  int previousOffset = 0;
  Future<PaymentPage>? request;

  @override
  void initState() {
    super.initState();
    final version = widget.plan.paymentVersion;
    if (version != null) request = load(version);
  }

  Future<PaymentPage> load(String version) {
    final repo =
        ref.read(financeRepositoryProvider) as PaymentHistoryRepository;
    return repo.paymentPage(version, offset, billsOnly: widget.billsOnly);
  }

  void move(int start) => setState(() {
    previousOffset = offset;
    offset = start;
    request = load(widget.plan.paymentVersion!);
  });

  Widget rows(List<Payment> entries, int total, int offset) {
    if (entries.isEmpty) {
      return Text(
        widget.billsOnly
            ? 'No bill payments yet.'
            : 'Your simulated payments will appear here.',
      );
    }
    final last = ((total - 1) ~/ 20) * 20;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (request != null && total > 20)
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous payments',
                onPressed: offset == 0 ? null : () => move(offset - 20),
                icon: const Icon(Icons.chevron_left),
              ),
              Text('${offset + 1}–${offset + entries.length} of $total'),
              IconButton(
                tooltip: 'Next payments',
                onPressed: offset >= last ? null : () => move(offset + 20),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        for (final payment in entries) widget.tile(payment),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (request == null) {
      final entries = widget.plan.payments
          .where((p) => !widget.billsOnly || p.billId != null)
          .toList();
      return rows(entries, entries.length, 0);
    }
    return FutureBuilder<PaymentPage>(
      future: request,
      builder: (context, state) {
        if (state.connectionState != ConnectionState.done) {
          const progress = LinearProgressIndicator(
            semanticsLabel: 'Loading payments',
          );
          final previous = state.data;
          if (previous == null) return progress;
          // Preserve scroll extent while the next page is in flight.
          return Stack(
            children: [
              ExcludeSemantics(
                child: AbsorbPointer(
                  child: Opacity(
                    opacity: 0.45,
                    child: rows(previous.rows, previous.total, previousOffset),
                  ),
                ),
              ),
              progress,
            ],
          );
        }
        if (state.hasError) {
          return TextButton(
            onPressed: () => ref.invalidate(snapshotProvider),
            child: const Text('Could not load payments. Refresh ledger'),
          );
        }
        final data = state.requireData;
        return rows(data.rows, data.total, offset);
      },
    );
  }
}
