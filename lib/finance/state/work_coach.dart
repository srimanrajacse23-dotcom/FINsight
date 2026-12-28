import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/work_coach.dart';
import 'work.dart';

final workCoachRepository = Provider(
  (ref) => WorkCoachRepository(ref.watch(workRepositoryProvider).api),
  dependencies: [workRepositoryProvider],
);
