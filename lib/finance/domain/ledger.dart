import 'money.dart';
import 'profile.dart';

enum AccountType { bank, cash }

enum TransactionType { income, expense, transfer, refund }

enum TransactionStatus { posted, pending, failed, reversed }

enum TransactionSource { demo, manual, recurring }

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
  Budget(this.profileId, this.limit, this.start, this.end) {
    if (limit.minor < 0 || !start.isUtc || !end.isUtc || !start.isBefore(end)) {
      throw ArgumentError('Invalid budget');
    }
  }
  final String profileId;
  final MonetaryAmount limit;
  final DateTime start, end;
  bool includes(DateTime instant) =>
      !instant.isBefore(start) && instant.isBefore(end);
}

class BillOccurrence {
  BillOccurrence(this.id, this.profileId, this.amount, this.due) {
    if (id.trim().isEmpty || amount.minor <= 0 || !due.isUtc) {
      throw ArgumentError('Invalid bill');
    }
  }
  final String id, profileId;
  final MonetaryAmount amount;
  final DateTime due;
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

class FinancialSnapshot {
  FinancialSnapshot._(
    this.profile,
    this.balances,
    this.totalBalance,
    this.cashflow,
    this.budget,
    this.safeToSpend,
    this.recentTransactions,
    this.history,
  );
  final FinancialProfile profile;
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
    final settled = <String>{};
    final posted = <Transaction>[];
    final schedule = {for (final b in bills) b.id: b};
    if (schedule.length != bills.length) throw ArgumentError('Duplicate bill');
    for (final t in entries) {
      if (!balances.containsKey(t.accountId) ||
          (t.destinationId != null && !balances.containsKey(t.destinationId))) {
        throw ArgumentError('Unknown account');
      }
      if (t.status != TransactionStatus.posted) continue;
      if (t.occurrenceId case final id?) {
        if (t.type != TransactionType.expense ||
            schedule[id]?.amount != t.amount ||
            !settled.add(id)) {
          throw ArgumentError('Invalid bill settlement');
        }
      }
      posted.add(t);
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
    for (final b in bills) {
      if (b.profileId != profile.id) throw ArgumentError('Foreign bill');
      if (!settled.contains(b.id) && b.due.isBefore(period.end)) {
        reserved = reserved + b.amount;
      }
    }
    final total = balances.values.fold(zero, (sum, v) => sum + v);
    final budget = BudgetData(period.limit, expenses);
    final available = total.minor < budget.remaining.minor
        ? total
        : budget.remaining;
    return FinancialSnapshot._(
      profile,
      Map.unmodifiable(balances),
      total,
      CashflowSummaryData(income, expenses),
      budget,
      available - reserved,
      List.unmodifiable(posted),
      List.unmodifiable(entries),
    );
  }
}

int compareTransactions(Transaction a, Transaction b) {
  final order = b.date.compareTo(a.date);
  return order == 0 ? a.id.compareTo(b.id) : order;
}
