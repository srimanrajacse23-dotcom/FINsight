import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/session.dart';
import '../data/life_plan_repository.dart';
import '../domain/life_plan.dart';
import 'finance.dart';

final lifeRepositoryProvider = Provider(
  (ref) => LifePlanRepository(ref.watch(apiProvider)),
  dependencies: [],
);
final lifePlanProvider = FutureProvider.autoDispose<PersonalPlan>(
  (ref) async {
    final repository = ref.watch(lifeRepositoryProvider);
    await ref.watch(snapshotProvider.future);
    if (!ref.mounted) throw StateError('Planning closed');
    return repository.get();
  },
  dependencies: [lifeRepositoryProvider, snapshotProvider],
  retry: (_, _) => null,
);
