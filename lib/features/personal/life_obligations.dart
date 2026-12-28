part of 'life_plan.dart';

class _Bill extends ConsumerWidget {
  const _Bill(this.data, this.item);
  final FinancialSnapshot data;
  final Obligation item;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    try {
      final pending = item.pending;
      final review = pending == null
          ? null
          : await (ref.read(
              financeRepositoryProvider,
            ) as PaymentHistoryRepository).paymentDetails(pending);
      if (!context.mounted) return;
      if (review != null &&
          (review.status != PaymentStatus.pending ||
              review.billId != item.id ||
              review.amount.minor != item.amount)) {
        throw StateError('Review changed');
      }
      await paymentFlow(
        context,
        data,
        bill: BillOccurrence(
          item.id,
          data.profile.id,
          MonetaryAmount(item.amount),
          item.due.toUtc(),
          name: item.name,
          frequency: item.frequency,
          pendingId: pending,
        ),
        pending: review,
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open this payment. Refreshing your plans.',
            ),
          ),
        );
        ref.invalidate(snapshotProvider);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paused = item.paused;
    final recurring = item.frequency != Frequency.once;
    void change(String action) {
      final message = switch (action) {
        'pause' => 'Release this schedule from reserves until resumed.',
        'resume' => 'Include the original due date in your commitments again.',
        'skip' => 'Skip this charge and keep the following renewal.',
        _ => 'Stop scheduling this bill in FINsight. Cancel separately with the provider.',
      };
      final title = action[0].toUpperCase() + action.substring(1);
      editRecord(
        context,
        '$title ${item.name}?',
        (_) => [Text(message)],
        (_, _) => ref.read(plannerProvider).schedule(item.id, action),
        action: title,
        success: 'Schedule updated',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${workMoney(item.amount)} · ${paused ? "Paused" : "Due"} ${localDate(item.due)}',
        ),
        Wrap(
          spacing: 8,
          children: [
            if (!paused)
              FilledButton.tonal(
                onPressed: () => _open(context, ref),
                child: Text(
                  item.pending != null
                      ? 'Review payment'
                      : recurring
                      ? 'Pay bill'
                      : 'Pay instalment',
                ),
              ),
            if (recurring && item.pending == null) ...[
              if (paused)
                TextButton(
                  onPressed: () => change('resume'),
                  child: const Text('Resume'),
                )
              else ...[
                TextButton(
                  onPressed: () => change('pause'),
                  child: const Text('Pause'),
                ),
                TextButton(
                  onPressed: () => change('skip'),
                  child: const Text('Skip'),
                ),
                TextButton(
                  onPressed: () => change('end'),
                  child: const Text('End'),
                ),
              ],
            ],
          ],
        ),
      ],
    );
  }
}

class _Subscriptions extends ConsumerWidget {
  const _Subscriptions(this.data, this.plan);
  final FinancialSnapshot data;
  final PersonalPlan plan;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final annual = annualCost(plan.renewals);
    void add([RepeatCandidate? suggestion]) {
      final id = 'sub-${newId()}';
      editRecord(
        context,
        suggestion == null ? 'Add subscription' : 'Review repeating charge',
        (f) => [
          if (suggestion == null) ...[
            f.text('Provider'),
            f.amount('Charge'),
            f.choice(
              'Frequency',
              Frequency.values
                  .where((v) => v != Frequency.once)
                  .map((v) => v.name),
              initial: 'monthly',
            ),
          ] else ...[
            Text(
              '${suggestion.name} · ${workMoney(suggestion.amount)} ${suggestion.frequency.name}',
            ),
            Text(
              'Recorded on ${suggestion.history.join(", ")}. Confirm these are renewals of the same service.',
            ),
          ],
          f.date('Next renewal', suggestion?.due ?? DateTime.now()),
          const Text('Adds a recurring bill for review. No automatic debit.'),
        ],
        (_, f) => ref
            .read(lifeRepositoryProvider)
            .subscribe(
              id,
              suggestion?.name ?? f['Provider'],
              suggestion?.amount ?? f.money('Charge').minor,
              suggestion?.frequency ?? Frequency.values.byName(f['Frequency']),
              f.dates['Next renewal']!,
              evidence: suggestion?.evidence,
            ),
        action: 'Track subscription',
        success: 'Subscription added to bills',
      );
    }

    return _Page(data, [
      _Section('Subscriptions & recurring bills', [
        Text(
          '${workMoney(annual)} a year at current rates',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const Text(
          'Includes active recurring bills. Weekly costs use 52 renewals per year. Changes here only affect your FINsight schedule.',
        ),
        FilledButton.icon(
          onPressed: () => add(),
          icon: const Icon(Icons.add),
          label: const Text('Add subscription'),
        ),
      ]),
      _Section('Possible subscriptions', [
        if (plan.suggestions.isEmpty)
          const Text(
            'No new matches. We look for three equal charges at regular intervals from the same provider.',
          ),
        for (final suggestion in plan.suggestions) ...[
          Text(
            '${suggestion.name} · ${workMoney(suggestion.amount)} ${suggestion.frequency.name}',
          ),
          OutlinedButton(
            onPressed: () => add(suggestion),
            child: Text('Review ${suggestion.name}'),
          ),
        ],
      ]),
      _Section('Renewals', [
        if (plan.renewals.isEmpty) const Text('No recurring bills yet.'),
        for (final item in plan.renewals) ...[
          Text(
            '${item.name} · ${item.frequency.name}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (!item.annual)
            const Text('Earlier charge · next renewal already scheduled'),
          _Bill(data, item),
          if (item != plan.renewals.last) const Divider(),
        ],
      ]),
    ]);
  }
}
