import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/session.dart';
import 'finance.dart';
import '../data/wallet_repository.dart';

final walletProvider = Provider(
  (ref) => WalletRepository(ref.watch(apiProvider)),
);
final walletHomeProvider = FutureProvider.autoDispose(
  (ref) async {
    final repo = ref.watch(walletProvider);
    await ref.watch(snapshotProvider.future);
    if (!ref.mounted) throw StateError('Session ended');
    return repo.home();
  },
  dependencies: [snapshotProvider],
  retry: (_, _) => null,
);
