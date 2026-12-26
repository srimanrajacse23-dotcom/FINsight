import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/session.dart';
import '../data/work_repository.dart';
import '../domain/profile.dart';
import '../domain/work.dart';

final workRepositoryProvider = Provider(
  (ref) => WorkRepository(ref.watch(apiProvider)),
  dependencies: [],
);
final workProvider = FutureProvider.autoDispose.family<WorkBook, ProfileType>(
  (ref, p) => ref.watch(workRepositoryProvider).load(p),
  dependencies: [workRepositoryProvider],
  retry: (_, _) => null,
);

final workPageProvider = FutureProvider.autoDispose
    .family<WorkBook, (ProfileType, int)>(
      (ref, k) => ref.watch(workRepositoryProvider).load(k.$1, page: k.$2),
      dependencies: [workRepositoryProvider],
      retry: (_, _) => null,
    );
