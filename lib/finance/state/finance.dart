import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/session.dart';
import '../data/demo_repository.dart';
import '../domain/ledger.dart';
import '../domain/repositories.dart';

/// AuthGate provides an isolated override for the entire signed-in subtree.
final financeRepositoryProvider = Provider<FinanceRepository>((ref) {
  if (backendMode) throw StateError('Missing authenticated scope');
  return DemoRepository(DateTime.now());
});
final snapshotProvider = FutureProvider<FinancialSnapshot>(
  (ref) => ref.watch(financeRepositoryProvider).snapshot(),
  retry: (_, _) => null,
);

final transactionCommandsProvider = Provider((ref) => TransactionCommands(ref));

class TransactionCommands {
  TransactionCommands(this.ref);
  final Ref ref;
  bool _busy = false;

  Future<void> submit(Future<void> Function(FinanceRepository) command) async {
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
