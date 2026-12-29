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

const phoneDemo = bool.fromEnvironment('LIVE_DEMO');

final pulseProvider = StreamProvider.autoDispose((ref) async* {
  final client = ref.watch(walletProvider);
  while (ref.mounted) {
    try {
      yield await client.pulse();
    } catch (_) {
      yield null;
    }
    await Future<void>.delayed(const Duration(seconds: 3));
  }
});

final requestStatus = StreamProvider.autoDispose.family<String, String>((
  ref,
  code,
) async* {
  final repo = ref.watch(walletProvider);
  while (ref.mounted) {
    try {
      final status = await repo.requestState(code);
      yield status;
      if (status != 'pending') return;
    } catch (_) {
      yield 'offline';
    }
    await Future<void>.delayed(const Duration(seconds: 3));
  }
});
