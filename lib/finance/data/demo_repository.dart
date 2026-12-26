import '../domain/transactions.dart';
import '../domain/ledger.dart';
import '../domain/money.dart';
import '../domain/profile.dart';
import '../domain/repositories.dart';

class DemoRepository implements FinanceRepository {
  @override
  final profile = const FinancialProfile(
    'personal-demo',
    'demo',
    ProfileType.personal,
  );
  @override
  bool get isDemo => true;
  List<Transaction> _entries = [];
  late final Budget _period;
  DemoRepository(DateTime now) {
    final today = now.toLocal();
    final start = DateTime(today.year, today.month).toUtc();
    final end = DateTime(today.year, today.month + 1).toUtc();
    _period = Budget(profile.id, MonetaryAmount(5000000), start, end);
    void add(
      String title,
      String category,
      int minor,
      Duration ago, {
      bool income = false,
    }) {
      final instant = now.toUtc().subtract(ago);
      _entries.add(
        Transaction(
          id: 'TXN${_entries.length + 1}',
          accountId: 'bank',
          title: title,
          category: category,
          amount: MonetaryAmount(minor),
          type: income ? TransactionType.income : TransactionType.expense,
          date: instant.isBefore(start) ? start : instant,
          source: TransactionSource.demo,
        ),
      );
    }

    add('Grocery Store', 'Shopping', 124050, const Duration(hours: 2));
    add('Metro Travel', 'Transport', 18000, const Duration(hours: 5));
    add('Cafe Coffee', 'Food & Dining', 64000, const Duration(days: 1));
    add(
      'Freelance Payment',
      'Income',
      400000,
      const Duration(days: 2),
      income: true,
    );
    add('Subscription', 'Entertainment', 49900, const Duration(days: 3));
    add(
      'Salary Credit',
      'Salary',
      5800000,
      const Duration(days: 5),
      income: true,
    );
    add('Rent', 'Housing', 3589050, const Duration(days: 6));
  }

  late final List<FinancialAccount> _accounts = List.unmodifiable([
    FinancialAccount(
      'bank',
      profile.id,
      AccountType.bank,
      MonetaryAmount(16070000),
    ),
    FinancialAccount('cash', profile.id, AccountType.cash, MonetaryAmount(0)),
  ]);
  late final List<BillOccurrence> _bills = List.unmodifiable([
    BillOccurrence(
      'utilities',
      profile.id,
      MonetaryAmount(175000),
      _period.end.subtract(const Duration(seconds: 1)),
    ),
  ]);
  @override
  Future<List<FinancialAccount>> accounts() async => _accounts;
  @override
  Future<List<Transaction>> transactions({
    TransactionQuery query = const TransactionQuery(),
  }) async => query.apply(_entries);
  @override
  Future<Transaction> transaction(String id) async =>
      _entries.singleWhere((t) => t.id == id);
  @override
  Future<Budget> budget() async => _period;
  @override
  Future<List<BillOccurrence>> bills() async => _bills;

  FinancialSnapshot _validate(List<Transaction> rows) =>
      FinancialSnapshot.calculate(
        profile: profile,
        accounts: _accounts,
        transactions: rows,
        period: _period,
        bills: _bills,
      );
  @override
  Future<FinancialSnapshot> snapshot() async => _validate(_entries);

  // No await between reading the current revision and publishing the validated copy.
  void _commit(List<Transaction> candidate) {
    _validate(candidate);
    _entries = candidate;
  }

  @override
  Future<void> create(
    TransactionDraft draft, {
    required String requestId,
  }) async {
    if (requestId.trim().isEmpty) throw ArgumentError('Missing request ID');
    final id = 'manual-$requestId';
    if (_entries.any((t) => t.id == id)) throw StateError('Already submitted');
    _commit([..._entries, draft.post(id)]);
  }

  void _replace(
    Transaction original,
    Transaction Function(Transaction) change,
  ) {
    final rows = [..._entries];
    final index = rows.indexWhere((t) => t.id == original.id);
    if (index < 0 || rows[index].revision != original.revision) {
      throw StateError('Record changed');
    }
    rows[index] = change(rows[index]);
    _commit(rows);
  }

  @override
  Future<void> edit(Transaction original, TransactionDraft draft) async =>
      _replace(original, (row) => draft.post(row.id, previous: row));
  @override
  Future<void> reverse(Transaction original) async =>
      _replace(original, (row) => row.reverse());
}
