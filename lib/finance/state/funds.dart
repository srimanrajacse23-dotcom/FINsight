import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/funds.dart';
import '../domain/profile.dart';
import '../data/funds_repository.dart';
import 'work.dart';

final fundsRepository = Provider.family<FundsRepository, ProfileType>(
  (ref, p) => FundsRepository(ref.watch(workRepositoryProvider).api, p),
  dependencies: [workRepositoryProvider],
);
final fundsProvider = FutureProvider.autoDispose.family<Funds, ProfileType>(
  (ref, p) {
    ref.watch(workProvider(p).future);
    return ref.watch(fundsRepository(p)).load();
  },
  dependencies: [fundsRepository, workProvider],
  retry: (_, _) => null,
);
