import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/session.dart';
import '../domain/profile.dart';
import '../domain/tools.dart';
import '../data/planner_repository.dart';
import 'finance.dart';

final plannerProvider = Provider(
  (ref) => PlannerRepository(ref.watch(apiProvider)),
  dependencies: [],
);
final bookProvider = FutureProvider.autoDispose.family<PlanBook, ProfileType>(
  (ref, p) => ref.watch(plannerProvider).load(p),
  dependencies: [plannerProvider],
  retry: (_, _) => null,
);
final calendarProvider = FutureProvider.autoDispose<List<CalendarEntry>>(
  (ref) async {
    final repo = ref.watch(plannerProvider);
    await ref.watch(snapshotProvider.future);
    if (!ref.mounted) throw StateError('Calendar closed');
    return repo.calendar();
  },
  dependencies: [plannerProvider, snapshotProvider],
  retry: (_, _) => null,
);

final marketProvider = StreamProvider.autoDispose<GoldQuote?>((ref) async* {
  final repo = ref.watch(plannerProvider);
  while (ref.mounted) {
    try {
      yield await repo.market();
    } catch (_) {
      yield null;
    }
    await Future<void>.delayed(const Duration(minutes: 1));
  }
}, dependencies: [plannerProvider]);

final priceHistoryProvider = FutureProvider.autoDispose(
  (ref) async {
    ref.watch(bookProvider(ProfileType.personal));
    return ref.watch(plannerProvider).prices();
  },
  dependencies: [bookProvider, plannerProvider],
  retry: (_, _) => null,
);
