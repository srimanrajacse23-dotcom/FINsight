import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/profile.dart';
import '../domain/centre.dart';
import '../data/centre_repository.dart';
import 'work.dart';

final centreRepository = Provider(
  (ref) => CentreRepository(ref.watch(workRepositoryProvider).api),
  dependencies: [workRepositoryProvider],
);
final centreProvider = FutureProvider.autoDispose
    .family<CentreOverview, ProfileType>(
      (ref, p) => ref.watch(centreRepository).overview(p),
      dependencies: [centreRepository],
      retry: (_, _) => null,
    );
final searchProvider = FutureProvider.autoDispose.family<Matches, Lookup>(
  (ref, q) => ref.watch(centreRepository).find(q),
  dependencies: [centreRepository],
  retry: (_, _) => null,
);
final vaultProvider = FutureProvider.autoDispose
    .family<List<VaultItem>, ProfileType>(
      (ref, p) => ref.watch(centreRepository).list(p),
      dependencies: [centreRepository],
      retry: (_, _) => null,
    );

final reviewProvider = FutureProvider.autoDispose.family<Review, ReviewQuery>(
  (ref, q) => ref.watch(centreRepository).review(q),
  dependencies: [centreRepository],
  retry: (_, _) => null,
);
final boardProvider = Provider.family<BoardLayout, ProfileType>((ref, p) {
  ref.watch(workRepositoryProvider);
  return BoardLayout();
}, dependencies: [workRepositoryProvider]);
