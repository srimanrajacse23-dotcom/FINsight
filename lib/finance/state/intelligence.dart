import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/session.dart';
import '../data/intelligence.dart';
import 'finance.dart';

final personalHistory = Provider<List<(String, String)>>((ref) {
  ref.watch(financeRepositoryProvider);
  return [];
}, dependencies: [financeRepositoryProvider]);
final intelligenceProvider = Provider(
  (ref) => IntelligenceRepository(ref.watch(apiProvider)),
);
final reportProvider = FutureProvider.autoDispose.family<Report, String>(
  (ref, filter) async {
    final repo = ref.watch(intelligenceProvider);
    await ref.watch(snapshotProvider.future);
    if (!ref.mounted) throw StateError('Report closed');
    return repo.overview(filter);
  },
  dependencies: [snapshotProvider],
  retry: (_, _) => null,
);

final backtestProvider = FutureProvider.autoDispose<Backtest>(
  (ref) async {
    final repo = ref.watch(intelligenceProvider);
    await ref.watch(snapshotProvider.future);
    if (!ref.mounted) throw StateError('Report closed');
    return repo.backtest();
  },
  dependencies: [snapshotProvider],
  retry: (_, _) => null,
);

final reportPageProvider = FutureProvider.autoDispose
    .family<ReportPage, PageRequest>(
      (ref, key) async {
        final repo = ref.watch(intelligenceProvider);
        await ref.watch(snapshotProvider.future);
        if (!ref.mounted) throw StateError('Report closed');
        return repo.page(key);
      },
      dependencies: [snapshotProvider],
      retry: (_, _) => null,
    );
