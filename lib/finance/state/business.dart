import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'work.dart';
import '../data/business_repository.dart';
import '../domain/business.dart';

final businessRepositoryProvider = Provider(
  (ref) => BusinessRepository(ref.watch(workRepositoryProvider).api),
  dependencies: [workRepositoryProvider],
);
final businessBooksProvider = FutureProvider.autoDispose<BusinessBooks>(
  (ref) => ref.watch(businessRepositoryProvider).load(),
  dependencies: [businessRepositoryProvider],
  retry: (_, _) => null,
);
