import 'dart:collection';

import 'money.dart';
import 'planning.dart';
import 'profile.dart';

enum AccountType { bank, cash }

enum TransactionType { income, expense, transfer, refund }

enum TransactionStatus { posted, pending, failed, reversed }

enum TransactionSource { demo, manual, recurring, payment }

class FinancialAccount {
  FinancialAccount(this.id, this.profileId, this.type, this.opening);
  final String id, profileId;
  final AccountType type;
  final MonetaryAmount opening;
}

/// A transfer is a single atomic record. Refunds link to a posted expense.
class Transaction {
  Transaction({
    required this.id,
    required this.accountId,
    required this.type,
    required this.amount,
    required DateTime date,
    required this.title,
    required this.category,
    this.merchant = '',
    this.revision = 0,
    this.destinationId,
    this.expenseId,
    this.occurrenceId,
    this.source = TransactionSource.manual,
    this.status = TransactionStatus.posted,
  }) : date = date.toUtc() {
    if (id.trim().isEmpty ||
        accountId.trim().isEmpty ||
        amount.minor <= 0 ||
        (type == TransactionType.transfer) != (destinationId != null) ||
        destinationId == accountId ||
        (type == TransactionType.refund) != (expenseId != null) ||
        (source == TransactionSource.recurring) != (occurrenceId != null) ||
        occurrenceId?.trim().isEmpty == true) {
      throw ArgumentError('Invalid transaction');
    }
  }
  final String id, accountId, title, category, merchant;
  final int revision;
  bool get editable =>
      status == TransactionStatus.posted &&
      source != TransactionSource.recurring &&
      source != TransactionSource.payment &&
      (type == TransactionType.income || type == TransactionType.expense);
  Transaction reverse() {
    if (status != TransactionStatus.posted) {
      throw StateError('Only posted transactions can be reversed');
    }
    return Transaction(
      id: id,
      accountId: accountId,
      type: type,
      amount: amount,
      date: date,
      title: title,
      category: category,
      merchant: merchant,
      source: source,
      expenseId: expenseId,
      destinationId: destinationId,
      occurrenceId: occurrenceId,
      status: TransactionStatus.reversed,
      revision: revision + 1,
    );
  }

  final String? destinationId, expenseId, occurrenceId;
  final DateTime date;
  final MonetaryAmount amount;
  final TransactionType type;
  final TransactionStatus status;
  final TransactionSource source;
  bool get isCredit =>
      type == TransactionType.income || type == TransactionType.refund;
}

class Budget {
  Budget(
    this.profileId,
    this.limit,
    this.start,
    this.end, {
    this.active = true,
    Map<String, MonetaryAmount> allocations = const {},
  }) : allocations = Map.unmodifiable(allocations) {
    final total = allocations.values.fold(
      MonetaryAmount(0),
      (sum, v) => sum + v,
    );
    if (total.minor > limit.minor ||
        allocations.entries.any((e) => e.key.isEmpty || e.value.minor <= 0)) {
      throw ArgumentError('Allocations must fit the monthly limit');
    }

    if (limit.minor < 0 || !start.isUtc || !end.isUtc || !start.isBefore(end)) {
      throw ArgumentError('Invalid budget');
    }
  }
  final String profileId;
  final MonetaryAmount limit;
  final bool active;
  final Map<String, MonetaryAmount> allocations;
  final DateTime start, end;
  bool includes(DateTime instant) =>
      !instant.isBefore(start) && instant.isBefore(end);
}

class BillOccurrence {
  BillOccurrence(
    this.id,
    this.profileId,
    this.amount,
    this.due, {
    this.name = 'Utilities',
    this.frequency = Frequency.once,
    this.hasSuccessor = false,
    this.pendingId,
    int? anchor,
  }) : anchor = anchor ?? due.toLocal().day {
    if (name.trim().isEmpty) throw ArgumentError('Bill name required');

    if (id.trim().isEmpty || amount.minor <= 0 || !due.isUtc) {
      throw ArgumentError('Invalid bill');
    }
  }
  final String id, profileId;
  final MonetaryAmount amount;
  final DateTime due;
  final String name;
  final Frequency frequency;
  final bool hasSuccessor;
  final String? pendingId;
  final int anchor;
  BillOccurrence next() {
    final d = due.toLocal();
    final months = switch (frequency) {
      Frequency.once => throw StateError('One-time bill'),
      Frequency.monthly => 1,
      Frequency.quarterly => 3,
      Frequency.yearly => 12,
      Frequency.weekly => 0,
    };
    final last = DateTime(d.year, d.month + months + 1, 0).day;
    final date = months == 0
        ? DateTime(d.year, d.month, d.day + 7)
        : DateTime(d.year, d.month + months, anchor.clamp(1, last));
    return BillOccurrence(
      '$id+',
      profileId,
      amount,
      date.toUtc(),
      name: name,
      frequency: frequency,
      anchor: anchor,
    );
  }
}

class CashflowSummaryData {
  CashflowSummaryData(this.income, this.expenses);
  final MonetaryAmount income, expenses;
  MonetaryAmount get net => income - expenses;
}

class BudgetData {
  BudgetData(this.monthlyBudget, this.spent);
  final MonetaryAmount monthlyBudget, spent;
  MonetaryAmount get remaining => monthlyBudget - spent;
  bool get isOverBudget => remaining.minor < 0;
  double get usedFraction => monthlyBudget.minor == 0
      ? (isOverBudget ? 1 : 0)
      : (spent.minor / monthlyBudget.minor).clamp(0.0, 1.0);
  // Display only. Avoid rounding a near-limit budget up to 100%.
  String get percentUsed => monthlyBudget.minor == 0
      ? '—'
      : '${(BigInt.from(spent.minor) * BigInt.from(100)) ~/ BigInt.from(monthlyBudget.minor)}%';
  bool get nearLimit =>
      monthlyBudget.minor > 0 &&
      spent.minor >= monthlyBudget.minor - monthlyBudget.minor ~/ 5;
}

/// Full-ledger facts accompanying a bounded preview of posted transactions.
class LedgerSummary {
  LedgerSummary({
    required this.version,
    required this.balances,
    required this.months,
    required this.income,
    required this.settled,
    required this.categories,
    this.unusual,
  });
  final String version;
  final Map<String, MonetaryAmount> balances;
  final List<Map<String, MonetaryAmount>> months;
  final MonetaryAmount income;
  final Set<String> settled;
  final List<String> categories;
  final String? unusual;
}

typedef ScheduleSummary = ({
  int total,
  String version,
  MonetaryAmount reserved,
});

class FinancialSnapshot {
  final ScheduleSummary? scheduleSummary;
  FinancialSnapshot._(
    this.profile,
    this.balances,
    this.totalBalance,
    this.cashflow,
    this.budget,
    this.safeToSpend,
    this.recentTransactions,
    this.history,
    this.period,
    this.plan,
    this.bills,
    this.reserved,
    this.accounts,
    this.summary,
    this.scheduleSummary,
  );
  final LedgerSummary? summary;
  final FinancialProfile profile;
  final Budget period;
  final PlanRecords plan;
  final List<BillOccurrence> bills;
  final List<FinancialAccount> accounts;
  final MonetaryAmount reserved;
  bool paid(String id) =>
      summary?.settled.contains(id) ??
      recentTransactions.any((t) => t.occurrenceId == id);
  List<BillOccurrence> get upcoming => bills.where((b) => !paid(b.id)).toList()
    ..sort(
      (a, b) => a.due == b.due ? a.id.compareTo(b.id) : a.due.compareTo(b.due),
    );
  Map<String, MonetaryAmount> spending(DateTime start, DateTime end) {
    if (summary != null) {
      if (start == period.start && end == period.end) {
        return summary!.months.last;
      }
      throw StateError('Use the reports service for custom periods');
    }
    final categories = <String, MonetaryAmount>{};
    final originals = {for (final t in recentTransactions) t.id: t};
    for (final t in recentTransactions) {
      if (t.date.isBefore(start) || !t.date.isBefore(end)) continue;
      if (t.type != TransactionType.expense &&
          t.type != TransactionType.refund) {
        continue;
      }
      final key = originals[t.expenseId]?.category ?? t.category;
      final current = categories[key] ?? MonetaryAmount(0);
      categories[key] = t.isCredit ? current - t.amount : current + t.amount;
    }
    return categories;
  }

  Map<String, BudgetData> get limits {
    final totals = spending(period.start, period.end);
    return period.allocations.map(
      (key, v) =>
          MapEntry(key, BudgetData(v, totals[key] ?? MonetaryAmount(0))),
    );
  }

  final Map<String, MonetaryAmount> balances;
  final MonetaryAmount totalBalance, safeToSpend;
  final CashflowSummaryData cashflow;
  final BudgetData budget;
  final List<Transaction> recentTransactions, history;

  /// All supplied records belong to a single profile. Reversed originals
  /// are excluded, restating history. Refunds reduce spend on the refund date.
  factory FinancialSnapshot.calculate({
    required FinancialProfile profile,
    required List<FinancialAccount> accounts,
    required List<Transaction> transactions,
    required Budget period,
    required List<BillOccurrence> bills,
    PlanRecords plan = const PlanRecords(),
    LedgerSummary? summary,
    ScheduleSummary? scheduleSummary,
  }) {
    final balances = <String, MonetaryAmount>{};
    for (final a in accounts) {
      if (a.profileId != profile.id ||
          a.id.trim().isEmpty ||
          balances.containsKey(a.id)) {
        throw ArgumentError('Invalid account');
      }
      balances[a.id] = a.opening;
    }
    if (period.profileId != profile.id) throw ArgumentError('Foreign budget');
    final entries = [...transactions]..sort(compareTransactions);
    final byId = {for (final t in entries) t.id: t};
    if (byId.length != entries.length) {
      throw ArgumentError('Duplicate transaction');
    }
    final zero = MonetaryAmount(0);
    var income = zero, expenses = zero, reserved = zero;
    final refunds = <String, MonetaryAmount>{};
    final settled = <String>{...?summary?.settled};
    if (summary != null) {
      if (summary.months.length != 4 ||
          summary.balances.length != balances.length ||
          !balances.keys.every(summary.balances.containsKey) ||
          entries.any(
            (t) =>
                t.status != TransactionStatus.posted ||
                !balances.containsKey(t.accountId),
          )) {
        throw StateError('Invalid reconciled summary');
      }
      balances.addAll(summary.balances);
      income = summary.income;
      expenses = summary.months.last.values.fold(zero, (a, b) => a + b);
    }
    var allPosted = true;
    final schedule = {for (final b in bills) b.id: b};
    if (schedule.length != bills.length) throw ArgumentError('Duplicate bill');
    for (final t in summary == null ? entries : const <Transaction>[]) {
      if (!balances.containsKey(t.accountId) ||
          (t.destinationId != null && !balances.containsKey(t.destinationId))) {
        throw ArgumentError('Unknown account');
      }
      if (t.status != TransactionStatus.posted) {
        allPosted = false;
        continue;
      }
      if (t.occurrenceId case final id?) {
        if (t.type != TransactionType.expense ||
            schedule[id]?.amount != t.amount ||
            !settled.add(id)) {
          throw ArgumentError('Invalid bill settlement');
        }
      }
      final value = t.amount;
      final current = balances[t.accountId]!;
      balances[t.accountId] = t.isCredit ? current + value : current - value;
      final included = period.includes(t.date);
      switch (t.type) {
        case TransactionType.transfer:
          balances[t.destinationId!] = balances[t.destinationId]! + value;
        case TransactionType.income:
          if (included) income = income + value;
        case TransactionType.expense:
          if (included) expenses = expenses + value;
        case TransactionType.refund:
          final original = byId[t.expenseId];
          if (original == null ||
              original.type != TransactionType.expense ||
              original.status != TransactionStatus.posted ||
              original.accountId != t.accountId ||
              t.date.isBefore(original.date)) {
            throw ArgumentError('Invalid refund reference');
          }
          final total = (refunds[original.id] ?? zero) + value;
          if (total.minor > original.amount.minor) {
            throw ArgumentError('Excess refund');
          }
          refunds[original.id] = total;
          if (included) expenses = expenses - value;
      }
    }
    if (scheduleSummary != null) {
      if (scheduleSummary.total < 0 ||
          bills.length != scheduleSummary.total.clamp(0, 10) ||
          scheduleSummary.reserved.minor < 0 ||
          scheduleSummary.version.isEmpty) {
        throw StateError('Invalid schedule summary');
      }
      reserved = scheduleSummary.reserved;
    }
    for (final b in bills) {
      if (b.profileId != profile.id) throw ArgumentError('Foreign bill');
      if (scheduleSummary != null) continue;
      if (!settled.contains(b.id) && b.due.isBefore(period.end)) {
        reserved = reserved + b.amount;
        // Project remaining cycles until the period ends. Materialised
        // successors are already counted by the outer loop.
        if (b.frequency != Frequency.once &&
            !b.hasSuccessor &&
            !schedule.containsKey('${b.id}+')) {
          var next = b.next();
          while (next.due.isBefore(period.end)) {
            reserved = reserved + next.amount;
            next = next.next();
          }
        }
      }
    }
    final total = balances.values.fold(zero, (sum, v) => sum + v);
    final budget = BudgetData(period.limit, expenses);
    final free = total - plan.earmarked;
    final available = !period.active || free.minor < budget.remaining.minor
        ? free
        : budget.remaining;
    // entries is a private sorted copy. Share it when every row is posted.
    final history = UnmodifiableListView(entries);
    return FinancialSnapshot._(
      profile,
      Map.unmodifiable(balances),
      total,
      CashflowSummaryData(income, expenses),
      budget,
      available - reserved,
      allPosted
          ? history
          : List.unmodifiable(
              entries.where((t) => t.status == TransactionStatus.posted),
            ),
      history,
      period,
      plan,
      List.unmodifiable(bills),
      reserved,
      List.unmodifiable(accounts),
      summary,
      scheduleSummary,
    );
  }
}

int compareTransactions(Transaction a, Transaction b) {
  final order = b.date.compareTo(a.date);
  return order == 0 ? a.id.compareTo(b.id) : order;
}
