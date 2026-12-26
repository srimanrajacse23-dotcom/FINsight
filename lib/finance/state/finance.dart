import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/demo_repository.dart';
import '../domain/ledger.dart';
import '../domain/repositories.dart';

/// Personal scope only until authenticated profile resolution is available.
final financeRepositoryProvider = Provider<FinanceRepository>(
  (ref) => DemoRepository(DateTime.now()),
);
final snapshotProvider = FutureProvider<FinancialSnapshot>(
  (ref) => ref.watch(financeRepositoryProvider).snapshot(),
  retry: (_, _) => null,
);

final transactionCommandsProvider = Provider((ref) => TransactionCommands(ref));

class TransactionCommands {
  TransactionCommands(this.ref);
  final Ref ref;
  bool _busy = false;

  Future<void> submit(
    Future<void> Function(TransactionRepository) command,
  ) async {
    if (_busy) throw StateError('Save in progress');
    _busy = true;
    try {
      await command(ref.read(financeRepositoryProvider));
      if (ref.mounted) ref.invalidate(snapshotProvider);
    } finally {
      _busy = false;
    }
  }
}
