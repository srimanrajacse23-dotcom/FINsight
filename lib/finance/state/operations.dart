import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/profile.dart';
import '../domain/operations.dart';
import '../data/operations_repository.dart';
import 'work.dart';

final operationsRepository = Provider.family<OperationsRepository, ProfileType>(
  (ref, p) => OperationsRepository(ref.watch(workRepositoryProvider).api, p),
  dependencies: [workRepositoryProvider],
);
final officeProvider = FutureProvider.autoDispose.family<Office, ProfileType>(
  (ref, p) => ref.watch(operationsRepository(p)).load(),
  dependencies: [operationsRepository],
  retry: (_, _) => null,
);
