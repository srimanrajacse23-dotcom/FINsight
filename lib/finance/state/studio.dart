import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/profile.dart';
import '../domain/studio.dart';
import '../data/studio_repository.dart';
import 'work.dart';

final studioRepository = Provider.family<StudioRepository, ProfileType>(
  (ref, p) => StudioRepository(ref.watch(workRepositoryProvider).api, p),
  dependencies: [workRepositoryProvider],
);
final studioProvider = FutureProvider.autoDispose
    .family<StudioBook, ProfileType>(
      (ref, p) => ref.watch(studioRepository(p)).load(),
      dependencies: [studioRepository],
      retry: (_, _) => null,
    );
