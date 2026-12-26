import 'ledger.dart';
import 'money.dart';

const transactionCategories = {
  TransactionType.income: [
    'Salary',
    'Income',
    'Freelance',
    'Interest',
    'Other',
  ],
  TransactionType.expense: [
    'Food & Dining',
    'Shopping',
    'Transport',
    'Housing',
    'Entertainment',
    'Utilities',
    'Health',
    'Other',
  ],
};

class TransactionDraft {
  const TransactionDraft({
    required this.type,
    required this.amount,
    required this.accountId,
    required this.category,
    required this.date,
    required this.description,
    this.merchant = '',
  });
  final TransactionType type;
  final MonetaryAmount amount;
  final String accountId, category, description, merchant;
  final DateTime date;

  Transaction post(String id, {Transaction? previous}) {
    if (transactionCategories[type]?.contains(category) != true ||
        amount.minor > 999999999999 ||
        description.trim().isEmpty ||
        description.length > 100 ||
        merchant.length > 80 ||
        date.isAfter(DateTime.now()) ||
        date.toLocal().year < 1900 ||
        (previous != null && (!previous.editable || previous.type != type))) {
      throw ArgumentError('Invalid transaction fields');
    }
    return Transaction(
      id: id,
      accountId: accountId,
      type: type,
      amount: amount,
      date: date,
      category: category,
      title: description.trim(),
      merchant: merchant.trim(),
      revision: (previous?.revision ?? -1) + 1,
      source: previous?.source ?? TransactionSource.manual,
    );
  }
}

class TransactionQuery {
  const TransactionQuery({
    this.search = '',
    this.type,
    this.category,
    this.accountId,
    this.from,
    this.until,
    this.oldest = false,
  });
  final String search;
  final TransactionType? type;
  final String? category, accountId;
  final DateTime? from, until;
  final bool oldest;

  List<Transaction> apply(Iterable<Transaction> history) {
    final term = search.trim().toLowerCase();
    final rows =
        history
            .where(
              (t) =>
                  (type == null || type == t.type) &&
                  (category == null || category == t.category) &&
                  (accountId == null ||
                      accountId == t.accountId ||
                      accountId == t.destinationId) &&
                  (from == null || !t.date.isBefore(from!)) &&
                  (until == null || t.date.isBefore(until!)) &&
                  [
                    t.title,
                    t.merchant,
                    t.category,
                    t.id,
                    t.accountId,
                    t.type.name,
                    t.status.name,
                  ].any((field) => field.toLowerCase().contains(term)),
            )
            .toList()
          ..sort(compareTransactions);
    return List.unmodifiable(oldest ? rows.reversed : rows);
  }
}
