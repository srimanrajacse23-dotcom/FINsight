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
  final List<Transaction> _entries = [];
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
  @override
  Future<List<FinancialAccount>> accounts() async => List.unmodifiable([
    FinancialAccount(
      'bank',
      profile.id,
      AccountType.bank,
      MonetaryAmount(16070000),
    ),
  ]);
  @override
  Future<List<Transaction>> transactions() async => List.unmodifiable(_entries);
  @override
  Future<Budget> budget() async => _period;
  @override
  Future<List<BillOccurrence>> bills() async => List.unmodifiable([
    BillOccurrence(
      'utilities',
      profile.id,
      MonetaryAmount(175000),
      _period.end.subtract(const Duration(seconds: 1)),
    ),
  ]);
  @override
  Future<FinancialSnapshot> snapshot() async => FinancialSnapshot.calculate(
    profile: profile,
    accounts: await accounts(),
    transactions: await transactions(),
    period: await budget(),
    bills: await bills(),
  );
}
