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
