import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/session.dart';
import '../data/receipt_repository.dart';
import '../domain/receipts.dart';
import 'finance.dart';

final receiptProvider = Provider<ReceiptRepository>(
  (ref) => RemoteReceiptRepository(ref.watch(apiProvider)),
  dependencies: [],
);

final expenseReviewProvider = FutureProvider.autoDispose
    .family<ReviewPage, int>(
      (ref, page) async {
        final repo = ref.watch(receiptProvider);
        await ref.watch(snapshotProvider.future);
        if (!ref.mounted) throw StateError('Review closed');
        return repo.review(page);
      },
      dependencies: [receiptProvider, snapshotProvider],
      retry: (_, _) => null,
    );
