import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/work_coach.dart';
import 'work.dart';
import '../domain/profile.dart';
import '../domain/work_coach.dart';

final localModelsProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(workCoachRepository).installed(),
  dependencies: [workCoachRepository],
  retry: (_, _) => null,
);
final chatProvider = Provider.family<List<(String, WorkAdvice)>, ProfileType>((
  ref,
  p,
) {
  ref.watch(workCoachRepository);
  return [];
}, dependencies: [workCoachRepository]);

final workCoachRepository = Provider(
  (ref) => WorkCoachRepository(ref.watch(workRepositoryProvider).api),
  dependencies: [workRepositoryProvider],
);
