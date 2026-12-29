import '../continuity.dart';
import '../../../shared/widgets/fin_feedback.dart';
import '../../planner/register.dart';
import '../../planner/policies.dart';
import '../../planner/calendar.dart';
import '../../../finance/domain/tools.dart';
import '../../../finance/domain/profile.dart';

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/session.dart';

import '../../../app/theme/app_colors.dart';
import '../../../finance/domain/ledger.dart';
import '../../../finance/domain/money.dart';
import '../../../finance/domain/planning.dart';
import '../../../finance/domain/transactions.dart';
import '../../../shared/widgets/finsight_section_card.dart';
import '../pay_screen.dart';
import '../widgets/payment_history.dart';
import '../widgets/budget_progress_card.dart';
import 'editor.dart';

class PlanningSections extends StatelessWidget {
  const PlanningSections(this.data, this.section, {super.key});
  final FinancialSnapshot data;
  final int section;
  @override
  Widget build(BuildContext context) => switch (section) {
    1 => budgets(context),
    2 => bills(context),
    3 => goals(context),
    _ => insurance(context),
  };

  Widget budgets(BuildContext context) {
    final categories = {
      ...transactionCategories[TransactionType.expense]!,
      ...data.period.allocations.keys,
      ...data.plan.archivedLimits.expand((v) => v.allocations.keys),
      if (backendMode)
        ...data.history
            .where((t) => t.type == TransactionType.expense)
            .map((t) => t.category),
    };
    String limitField(String c) =>
        transactionCategories[TransactionType.expense]!.contains(c)
        ? c
        : 'Limit · $c';
    final active = data.period.active;
    void edit([ArchivedBudget? copy]) => editRecord(
      context,
      active ? 'Edit budget' : 'New monthly budget',
      (f) => [
        f.amount(
          'Monthly limit',
          copy?.limit ?? (active ? data.period.limit : null),
        ),
        const Text(
          'Optional category allocations must fit the monthly limit. Leave a field empty to remove its limit.',
        ),
        for (final c in categories)
          f.amount(
            limitField(c),
            (copy?.allocations ?? data.period.allocations)[c],
            true,
          ),
      ],
      (repo, f) => repo.setBudget(f.money('Monthly limit'), {
        for (final c in categories)
          if (f[limitField(c)].isNotEmpty) c: f.money(limitField(c)),
      }),
      success: 'Monthly budget saved',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (active) BudgetProgressCard(budget: data.budget),
        if (backendMode) const RenewBudget(),
        FinsightSectionCard(
          title: 'Category allocations',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if (data.limits.isEmpty)
                const Text('Set a limit for any spending category.'),
              for (final e in data.limits.entries) ...[
                Text(
                  '${e.key} · ${formatRupees(e.value.spent)} of ${formatRupees(e.value.monthlyBudget)}',
                ),
                FinMeter(
                  semanticsValue: e.value.percentUsed,
                  value: e.value.usedFraction,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(8),
                  color: e.value.isOverBudget
                      ? AppColors.expense
                      : e.value.nearLimit
                      ? AppColors.gold
                      : AppColors.positive,
                  semanticsLabel: e.key,
                ),
                Text(
                  '${formatRupees(e.value.remaining)} left · ${e.value.percentUsed} used${e.value.isOverBudget
                      ? ' · Over budget'
                      : e.value.nearLimit
                      ? ' · Near limit'
                      : ''}',
                ),
              ],
              FilledButton(
                onPressed: edit,
                child: Text(active ? 'Edit budget' : 'Create budget'),
              ),
              if (active)
                TextButton(
                  onPressed: () => editRecord(
                    context,
                    'Archive budget?',
                    (_) => [
                      const Text(
                        'This releases the monthly limit and category allocations. Recorded expenses stay in history.',
                      ),
                    ],
                    (r, _) => r.archiveBudget(),
                    action: 'Archive',
                  ),
                  child: const Text('Archive budget'),
                ),
              for (final limit in data.plan.archivedLimits)
                TextButton(
                  onPressed: () => edit(limit),
                  child: Text(
                    'Copy limits · ${localDate(limit.start)} · ${formatRupees(limit.limit)}',
                  ),
                ),
              for (final limit in data.plan.archivedLimits)
                Text(
                  'Archived · ${localDate(limit.start)} · ${formatRupees(limit.limit)} · ${limit.allocations.length} allocations',
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget bills(BuildContext context) {
    void edit([BillOccurrence? bill]) => editRecord(
      context,
      bill == null ? 'Add recurring bill' : 'Edit bill',
      (f) => [
        f.text('Bill name', initial: bill?.name ?? ''),
        f.amount('Amount', bill?.amount),
        f.date('Due', bill?.due ?? DateTime.now()),
        f.choice(
          'Frequency',
          Frequency.values.map((v) => v.name),
          initial: bill?.frequency.name ?? 'monthly',
        ),
      ],
      (r, f) => r.saveBill(
        BillOccurrence(
          bill?.id ?? newId(),
          data.profile.id,
          f.money('Amount'),
          f.dates['Due']!.toUtc(),
          name: f['Bill name'],
          frequency: Frequency.values.byName(f['Frequency']),
        ),
        edit: bill != null,
      ),
      success: 'Bill saved',
    );
    return FinsightSectionCard(
      title: 'Recurring bills',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          FilledButton(onPressed: () => edit(), child: const Text('Add bill')),
          const Text(
            'Payments are simulated. Confirming a payment records an expense.',
          ),
          if (data.scheduleSummary != null) const CalendarLink(),
          ActiveBills(data, onEdit: edit),
          Text('Bill history', style: Theme.of(context).textTheme.titleMedium),
          PaymentHistory(
            plan: data.plan,
            billsOnly: true,
            tile: (p) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                '${p.description} · ${formatRupees(p.amount)} · ${p.status == PaymentStatus.successful ? 'Paid' : p.status.name} · ${localDate(p.date)}'
                '${p.due == null ? "" : "\nDue ${localDate(p.due!)} · ${p.frequency!.name}"}',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget goals(BuildContext context) {
    void edit([SavingsGoal? g]) => editRecord(
      context,
      g == null ? 'New goal' : 'Edit goal',
      (f) => [
        f.text('Goal name', initial: g?.name ?? ''),
        f.amount('Target amount', g?.target),
        f.date(
          'Target date',
          g?.deadline ?? DateTime.now().add(const Duration(days: 90)),
        ),
      ],
      (r, f) => r.saveGoal(
        SavingsGoal(
          g?.id ?? newId(),
          f['Goal name'],
          f.money('Target amount'),
          f.dates['Target date']!,
          saved: g?.saved,
        ),
      ),
      success: 'Goal saved',
    );
    return FinsightSectionCard(
      title: 'Savings goals',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          const Text(
            'Contributions set aside cash without recording expenses. Archiving releases the reserve.',
          ),
          FilledButton(
            onPressed: () => edit(),
            child: const Text('Create goal'),
          ),
          for (final g in data.plan.goals) ...[
            Text(
              '${g.name} · ${g.archived ? 'Archived' : localDate(g.deadline)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            FinMeter(value: g.progress, semanticsLabel: g.name),
            Text('${formatRupees(g.saved)} of ${formatRupees(g.target)}'),
            if (!g.archived && g.remaining.minor > 0)
              Text(
                g.deadline.isBefore(DateUtils.dateOnly(DateTime.now()))
                    ? 'Past target date · ${formatRupees(g.remaining)} left'
                    : '${formatRupees(goalPace(g, DateTime.now()))} per month starting this month',
              ),
            if (!g.archived)
              Wrap(
                children: [
                  if (g.remaining.minor > 0)
                    TextButton(
                      onPressed: () => editRecord(
                        context,
                        'Contribute to ${g.name}',
                        (f) => [f.amount('Contribution')],
                        (r, f) => r.contribute(g.id, f.money('Contribution')),
                        success: 'Contribution saved',
                      ),
                      child: const Text('Contribute'),
                    ),
                  TextButton(
                    onPressed: () => edit(g),
                    child: const Text('Edit'),
                  ),
                  TextButton(
                    onPressed: () => editRecord(
                      context,
                      'Archive goal?',
                      (_) => [
                        Text(
                          'Release ${formatRupees(g.saved)} reserved for ${g.name}?',
                        ),
                      ],
                      (r, _) => r.saveGoal(
                        SavingsGoal(
                          g.id,
                          g.name,
                          g.target,
                          g.deadline,
                          saved: g.saved,
                          archived: true,
                        ),
                      ),
                      action: 'Archive',
                    ),
                    child: const Text('Archive'),
                  ),
                ],
              ),
            const Divider(),
          ],
        ],
      ),
    );
  }

  Widget insurance(BuildContext context) {
    final now = DateTime.now();
    final year = DateTime(now.year + 1, now.month, now.day);
    void add() => editRecord(
      context,
      'New policy',
      (f) => [
        const Text('Use fictional data only. PNG or JPEG only.'),
        f.text('Provider'),
        f.text('Policy type'),
        f.text('Policy number', private: true),
        f.amount('Premium'),
        f.amount('Coverage'),
        f.date('Start', now),
        f.date('Renewal', year),
        f.date('Expiry', year),
        f.attachment(),
      ],
      (r, f) => r.addPolicy(
        Policy(
          provider: f['Provider'],
          kind: f['Policy type'],
          number: f['Policy number'],
          premium: f.money('Premium'),
          coverage: f.money('Coverage'),
          start: f.dates['Start']!,
          renewal: f.dates['Renewal']!,
          expiry: f.dates['Expiry']!,
          image: f.image,
        ),
      ),
      success: 'Policy added',
    );
    return FinsightSectionCard(
      title: 'Insurance',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          const Text(
            'Use fictional policies only. Premiums count toward bills only when scheduled.',
          ),
          FilledButton(onPressed: add, child: const Text('Add policy')),
          if (backendMode)
            const RegisterLink(ProfileType.personal, claims: true),
          for (final kind in data.plan.policies.map((p) => p.kind).toSet())
            Text(
              '$kind · ${formatRupees(data.plan.policies.where((p) => p.kind == kind && p.status(now) != "Expired" && p.status(now) != "Upcoming").fold(MonetaryAmount(0), (v, p) => v + p.coverage))} current coverage',
            ),
          for (final p in data.plan.policies) ...[
            Text(
              '${p.provider} · ${p.kind} · ${p.status(now)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              '${p.masked}\nPremium ${formatRupees(p.premium)} · Coverage ${formatRupees(p.coverage)}\nStart ${localDate(p.start)}\nRenewal ${localDate(p.renewal)}\nExpiry ${localDate(p.expiry)}',
            ),
            if (p.id != null) PolicyActions(p),
            if (p.documentId != null)
              TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  animationStyle: finModalMotion(context),
                  builder: (_) => _DocumentDialog(p.documentId!),
                ),
                child: const Text('View attachment'),
              ),
            if (p.image != null)
              TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  animationStyle: finModalMotion(context),
                  builder: (c) => AlertDialog(
                    title: const Text('Policy image'),
                    content: SizedBox(
                      width: 600,
                      height: 400,
                      child: InteractiveViewer(
                        child: Image.memory(
                          p.image!,
                          errorBuilder: (_, _, _) =>
                              const Text('Cannot display image'),
                        ),
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
                child: const Text('View attachment'),
              ),
            const Divider(),
          ],
        ],
      ),
    );
  }
}

final _attachment = FutureProvider.autoDispose.family<Uint8List, String>(
  (ref, key) => ref.watch(apiProvider).attachment(key),
  retry: (_, _) => null,
);

class _DocumentDialog extends ConsumerWidget {
  const _DocumentDialog(this.id);
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) => AlertDialog(
    title: const Text('Policy image'),
    content: SizedBox(
      width: 600,
      height: 400,
      child: ref
          .watch(_attachment(id))
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => TextButton(
              onPressed: () => ref.invalidate(_attachment(id)),
              child: const Text('Cannot load image · Retry'),
            ),
            data: (bytes) => InteractiveViewer(
              child: Image.memory(
                bytes,
                errorBuilder: (_, _, _) => const Text('Cannot display image'),
              ),
            ),
          ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}
