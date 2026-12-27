import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/personal/account_setup.dart';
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
          data: (data) => !demo && data.accounts.isEmpty
              ? const Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(20),
                    child: Column(
                      spacing: 16,
                      children: [
                        Text('Start your personal ledger'),
                        Text('Create a bank or cash account to get started.'),
                        Text(
                          'Use fictional data. Enter an opening balance or leave it blank for zero. You can then record a transaction and set an optional monthly budget.',
                          textAlign: TextAlign.center,
                        ),
                        AddAccount(),
                      ],
                    ),
                  ),
                )
              : builder(data, demo),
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
