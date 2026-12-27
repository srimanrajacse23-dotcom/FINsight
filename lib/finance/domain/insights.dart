import 'ledger.dart';
import 'money.dart';
import 'purchase.dart';

abstract interface class GuidanceService {
  String answer(String question);
}

/// Local, deterministic session analytics. No network or external inference.
class Insights implements GuidanceService {
  Insights(this.data, {this.includeDemoForecast = true});
  final bool includeDemoForecast;
  final FinancialSnapshot data;
  late final current = data.period.start.toLocal();
  late final categories =
      data.spending(data.period.start, data.period.end).entries.toList()
        ..sort((a, b) => b.value.minor.compareTo(a.value.minor));
  late final monthly = [for (int i = 3; i >= 0; i--) _month(i)];
  MonetaryAmount? _month(int offset) {
    final start = DateTime(current.year, current.month - offset).toUtc();
    final end = DateTime(current.year, current.month - offset + 1).toUtc();
    final map = data.summary?.months[3 - offset] ?? data.spending(start, end);
    if (map.isEmpty) return null;
    return map.values.fold<MonetaryAmount>(MonetaryAmount(0), (a, b) => a + b);
  }

  String get comparison {
    final last = monthly[2];
    if (last == null) return 'No spending recorded last month for comparison.';
    final change = data.cashflow.expenses - last;
    return 'Month to date vs full previous month: ${formatRupees(change)} change.';
  }

  String? get forecast {
    final values = monthly.take(3).whereType<MonetaryAmount>().toList();
    if (values.length < 3) return null;
    final total = values.fold(
      BigInt.zero,
      (sum, v) => sum + BigInt.from(v.minor),
    );
    return 'Monthly forecast · ${formatRupees(MonetaryAmount((total ~/ BigInt.from(3)).toInt()))} based on three prior months with recorded spending.';
  }

  String get top => categories.isEmpty || categories.first.value.minor <= 0
      ? 'No positive category spending yet.'
      : '${categories.first.key} leads at ${formatRupees(categories.first.value)}.';
  String get bills => data.upcoming.isEmpty
      ? 'No upcoming bills.'
      : data.upcoming
            .map(
              (b) =>
                  '${b.name} · ${formatRupees(b.amount)} due ${b.due.toLocal().toString().split(' ').first}',
            )
            .join('\n');
  String get savings =>
      'Income less expenses: ${formatRupees(data.cashflow.net)}. Active goal reserves: ${formatRupees(data.plan.earmarked)}.';
  String get budget => !data.period.active
      ? 'No active monthly budget.'
      : '${formatRupees(data.budget.remaining)} remaining after ${formatRupees(data.budget.spent)} of ${formatRupees(data.period.limit)}.';
  int get balancePoints =>
      data.cashflow.income.minor > 0 && data.cashflow.net.minor >= 0 ? 25 : 0;
  int get savingsPoints =>
      data.cashflow.income.minor > 0 &&
          data.cashflow.net.minor >= (data.cashflow.income.minor - 1) ~/ 10 + 1
      ? 25
      : 0;
  int get budgetPoints =>
      data.period.active && !data.budget.isOverBudget ? 25 : 0;
  int get reservePoints => data.safeToSpend.minor >= 0 ? 25 : 0;
  int get score => balancePoints + savingsPoints + budgetPoints + reservePoints;
  String get explanation =>
      'Illustrative, unvalidated · 25 points each\nIncome covers expenses +$balancePoints\nSaved at least 10% +$savingsPoints\nWithin budget +$budgetPoints\nRoom for commitments +$reservePoints';
  List<String> get insights {
    final costs =
        data.recentTransactions
            .where(
              (t) =>
                  t.type == TransactionType.expense &&
                  data.period.includes(t.date),
            )
            .toList()
          ..sort((a, b) => a.amount.minor.compareTo(b.amount.minor));
    final unusual =
        costs.length >= 4 &&
        BigInt.from(costs.last.amount.minor) >
            BigInt.from(costs[(costs.length - 1) ~/ 2].amount.minor) *
                BigInt.from(3);
    final outlier = data.summary != null
        ? data.summary!.unusual
        : unusual
        ? costs.last.title
        : null;
    return [
      if (data.period.active && data.budget.nearLimit)
        'Monthly budget: ${data.budget.percentUsed} used.',
      for (final entry in data.limits.entries)
        if (entry.value.nearLimit)
          '${entry.key}: ${entry.value.percentUsed} of allocation used.',
      if (data.safeToSpend.minor < 0)
        'Shortfall after reserves: ${formatRupees(data.safeToSpend.abs())}.',
      if (outlier != null)
        'Large expense · $outlier is over 3× the lower median posted expense this month.',
      comparison,
      if (data.upcoming.isNotEmpty)
        'Next bill · ${data.upcoming.first.name} · ${formatRupees(data.upcoming.first.amount)}',
      for (final g in data.plan.goals)
        if (!g.archived)
          '${g.name} · ${formatRupees(g.saved)} saved of ${formatRupees(g.target)}.',
      if (categories.isNotEmpty && categories.first.value.minor > 0)
        'A 5% reduction in ${categories.first.key} would free about ${formatRupees(MonetaryAmount(categories.first.value.minor ~/ 20))}.',
      if (includeDemoForecast) ?forecast,
    ];
  }

  @override
  String answer(String question) {
    final q = question.toLowerCase();
    if (q.contains('afford') || q.contains('purchase')) {
      final raw = RegExp(r'[-+]?\d[\d,.]*').firstMatch(q)?.group(0);
      final valid =
          raw != null &&
          RegExp(
            r'^(?:\d+|\d{1,3}(?:,\d{2})*,\d{3}|\d{1,3}(?:,\d{3})+)(?:\.\d{1,2})?$',
          ).hasMatch(raw);
      final cost = valid ? parseAmount(raw.replaceAll(',', '')) : null;
      if (cost == null) return 'Enter a positive purchase amount in rupees.';
      final impact = PurchaseImpact(data, cost);
      return '${impact.verdict}. ${impact.reason}. Safe to spend after purchase: ${formatRupees(impact.allowance)}.';
    }
    if (q.contains('bill') || q.contains('commit')) return bills;
    if (q.contains('budget')) return budget;
    if (q.contains('sav')) return savings;
    if (q.contains('categor') || q.contains('most')) return top;
    if (q.contains('forecast')) {
      return forecast ?? 'Need spending in each of three preceding months.';
    }
    if (q.contains('change') || q.contains('last month')) return comparison;
    if (q.contains('spen') || q.contains('expense')) {
      return '${formatRupees(data.cashflow.expenses)} this month. Posted expenses less refunds, excluding transfers.';
    }
    if (q.contains('summary') || q.contains('income')) {
      return 'Income ${formatRupees(data.cashflow.income)}. $savings $budget';
    }
    return 'I can explain spending, savings, bills, budgets, forecasts and purchases. Try a suggested question.';
  }
}
