import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/domain/ledger.dart';
import '../../finance/state/finance.dart';

const demoNote = 'Simulated demo data · No real money';

class FinancialView extends ConsumerWidget {
  const FinancialView({super.key, required this.builder});
  final Widget Function(FinancialSnapshot data, bool demo) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final demo = ref.watch(
      financeRepositoryProvider.select((repo) => repo.isDemo),
    );
    return ref
        .watch(snapshotProvider)
        .when(
          skipLoadingOnRefresh: false,
          data: (data) => builder(data, demo),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(snapshotProvider),
              child: const Text('Could not load financial data. Retry'),
            ),
          ),
        );
  }
}
