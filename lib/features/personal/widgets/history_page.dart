import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../finance/domain/ledger.dart';
import '../../../finance/domain/repositories.dart';
import '../../../finance/domain/transactions.dart';
import '../../../finance/state/finance.dart';
import 'recent_transactions.dart';

/// Replacing the query disposes its page, including any pending debounce.
class HistoryPage extends ConsumerStatefulWidget {
  HistoryPage({
    required this.query,
    required LedgerSummary summary,
    required this.onTap,
  }) : version = summary.version,
       super(
         key: ValueKey((
           query.search,
           query.accountId,
           query.category,
           query.type,
           query.from,
           query.until,
           query.oldest,
           summary,
         )),
       );
  final TransactionQuery query;
  final String version;
  final ValueChanged<Transaction> onTap;

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  int offset = 0;
  late Future<TransactionPage> page;

  @override
  void initState() {
    super.initState();
    page = load();
  }

  Future<TransactionPage> load() async {
    if (widget.query.search.isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    if (!mounted) return (rows: <Transaction>[], more: false);
    final repository = ref.read(financeRepositoryProvider) as HistoryRepository;
    return repository.searchHistory(widget.query, offset, widget.version);
  }

  void move(int next) => setState(() {
    offset = next;
    page = load();
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<TransactionPage>(
    future: page,
    builder: (context, state) {
      if (state.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator(semanticsLabel: 'Loading history');
      }
      if (state.hasError) {
        return TextButton(
          onPressed: () {
            ref.invalidate(snapshotProvider);
            if (ModalRoute.of(context) is DialogRoute) Navigator.pop(context);
          },
          child: const Text('Could not load history. Refresh ledger'),
        );
      }
      final result = state.requireData;
      if (result.rows.isEmpty) {
        return const Center(child: Text('No matching transactions'));
      }
      return Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous page',
                onPressed: offset == 0 ? null : () => move(offset - 20),
                icon: const Icon(Icons.chevron_left),
              ),
              Text('Page ${offset ~/ 20 + 1}'),
              IconButton(
                tooltip: 'Next page',
                onPressed: result.more ? () => move(offset + 20) : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          RecentTransactions(
            title: 'History · ${offset + 1}–${offset + result.rows.length}',
            transactions: result.rows,
            onTransactionTap: widget.onTap,
          ),
        ],
      );
    },
  );
}
