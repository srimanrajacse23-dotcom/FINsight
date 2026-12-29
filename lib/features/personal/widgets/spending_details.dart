import '../../../shared/widgets/fin_feedback.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../finance/domain/ledger.dart';
import '../../../finance/domain/money.dart';
import '../../planner/calendar.dart';
import '../plan/editor.dart';

void spendingDetails(BuildContext context, FinancialSnapshot data) {
  const offset = Duration(hours: 5, minutes: 30);
  final today = DateTime.now().toUtc().add(offset);
  final days = data.period.end
      .toUtc()
      .add(offset)
      .difference(DateTime.utc(today.year, today.month, today.day))
      .inDays
      .clamp(1, 31);
  final free = data.totalBalance - data.plan.earmarked;
  final limited =
      data.period.active && data.budget.remaining.minor < free.minor;
  showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: finModalMotion(context),
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) {
      Widget row(String label, MonetaryAmount value, {PlanSection? target}) =>
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(label),
            subtitle: Text(formatRupees(value)),
            trailing: target == null ? null : const Icon(Icons.chevron_right),
            onTap: target == null
                ? null
                : () {
                    Navigator.pop(sheet);
                    context.go(AppRoutes.plan(target));
                  },
          );
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'How much can I spend?',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            row('Total balance', data.totalBalance),
            row(
              'Set aside for goals',
              data.plan.earmarked,
              target: PlanSection.goals,
            ),
            row('Cash after goals', free),
            if (data.period.active)
              row(
                'Budget remaining',
                data.budget.remaining,
                target: PlanSection.budgets,
              ),
            Text(
              limited
                  ? 'The remaining budget is lower, so it sets the limit.'
                  : 'Cash after goals sets the limit.',
            ),
            row(
              'Subtract bills through month end',
              data.reserved,
              target: PlanSection.bills,
            ),
            const Divider(),
            row(
              data.safeToSpend.minor < 0 ? 'Shortfall' : 'Safe to spend',
              data.safeToSpend.abs(),
            ),
            if (data.safeToSpend.minor > 0)
              row(
                'Daily average for the remaining $days days',
                MonetaryAmount(data.safeToSpend.minor ~/ days),
              ),
          ],
        ),
      );
    },
  );
}

bool hasReviews(FinancialSnapshot data) {
  final soon = DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 30));
  return data.safeToSpend.minor < 0 ||
      (data.budget.nearLimit && data.period.active) ||
      data.limits.values.any((v) => v.nearLimit) ||
      data.plan.policies.any((p) => !p.renewal.isAfter(soon)) ||
      data.plan.goals.any(
        (g) =>
            !g.archived && g.remaining.minor > 0 && g.deadline.isBefore(soon),
      ) ||
      data.upcoming.isNotEmpty;
}

void reviewAlerts(BuildContext context, FinancialSnapshot data) {
  showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: finModalMotion(context),
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) {
      Widget link(IconData icon, String label, PlanSection section) => ListTile(
        leading: Icon(icon),
        title: Text(label),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          Navigator.pop(sheet);
          context.go(AppRoutes.plan(section));
        },
      );
      final today = DateUtils.dateOnly(DateTime.now());
      final items = [
        if (data.safeToSpend.minor < 0)
          ListTile(
            title: Text('Shortfall · ${formatRupees(data.safeToSpend.abs())}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.pop(sheet);
              spendingDetails(context, data);
            },
          ),
        if (data.budget.nearLimit && data.period.active)
          link(
            Icons.pie_chart_outline,
            'Budget · ${data.budget.percentUsed} used',
            PlanSection.budgets,
          ),
        for (final entry in data.limits.entries)
          if (entry.value.nearLimit)
            link(
              Icons.trending_up,
              '${entry.key} · ${entry.value.percentUsed} used',
              PlanSection.budgets,
            ),
        for (final p
            in (data.plan.policies.toList()
              ..sort((a, b) => a.renewal.compareTo(b.renewal))))
          if (!p.renewal.isAfter(today.add(const Duration(days: 30))))
            link(
              Icons.shield_outlined,
              '${p.provider} · ${p.renewal.isBefore(today) ? p.status(today) : "Renewal in ${DateUtils.dateOnly(p.renewal).difference(today).inDays} days"}',
              PlanSection.insurance,
            ),
        for (final g
            in (data.plan.goals.toList()
              ..sort((a, b) => a.deadline.compareTo(b.deadline))))
          if (!g.archived &&
              g.remaining.minor > 0 &&
              g.deadline.isBefore(today.add(const Duration(days: 30))))
            link(
              Icons.flag_outlined,
              '${g.name} · ${formatRupees(g.remaining)} left',
              PlanSection.goals,
            ),
        if (data.upcoming.isNotEmpty)
          if (data.scheduleSummary == null)
            link(
              Icons.receipt_long,
              'Next bill · ${data.upcoming.first.name}',
              PlanSection.bills,
            )
          else
            ListTile(
              leading: const Icon(Icons.event_note),
              title: Text('Next bill · ${data.upcoming.first.name}'),
              subtitle: Text(
                '${localDate(data.upcoming.first.due)} · Review all ${data.scheduleSummary!.total} active bills',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(sheet);
                openCalendar(context);
              },
            ),
      ];
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          Text('Things to review', style: Theme.of(sheet).textTheme.titleLarge),
          if (items.isEmpty) const Text('All caught up.'),
          ...items,
        ],
      );
    },
  );
}
