import '../domain/ledger.dart';
import '../domain/money.dart';
import '../domain/planning.dart';
import '../domain/profile.dart';
import '../domain/repositories.dart';
import '../domain/transactions.dart';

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
  late Budget _period;
  PlanRecords _plan = const PlanRecords();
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
  late List<BillOccurrence> _bills = List.unmodifiable([
    BillOccurrence(
      'utilities',
      profile.id,
      MonetaryAmount(175000),
      _period.end.subtract(const Duration(seconds: 1)),
      frequency: Frequency.monthly,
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

  FinancialSnapshot _validate(
    List<Transaction> rows, {
    Budget? period,
    List<BillOccurrence>? bills,
    PlanRecords? plan,
  }) => FinancialSnapshot.calculate(
    profile: profile,
    accounts: _accounts,
    transactions: rows,
    period: period ?? _period,
    bills: bills ?? _bills,
    plan: plan ?? _plan,
  );
  @override
  Future<FinancialSnapshot> snapshot() async => _validate(_entries);

  // No await between reading the current revision and publishing the validated copy.
  void _commit(
    List<Transaction> candidate, {
    Budget? period,
    List<BillOccurrence>? bills,
    PlanRecords? plan,
  }) {
    _validate(candidate, period: period, bills: bills, plan: plan);
    if (period != null) _period = period;
    if (bills != null) _bills = List.unmodifiable(bills);
    if (plan != null) _plan = plan;
    _entries = candidate;
  }

  @override
  Future<void> create(
    TransactionDraft draft, {
    required String requestId,
  }) async {
    if (requestId.trim().isEmpty) throw ArgumentError('Missing request ID');
    final id = 'manual-$requestId';
    if (_plan.payments.any((p) => p.id == id) ||
        _entries.any((t) => t.id == id)) {
      throw StateError('Already submitted');
    }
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
    final reversed = rows[index].status == TransactionStatus.reversed;
    _commit(
      rows,
      plan: reversed
          ? _plan.update(
              payments: _plan.payments.map(
                (p) => p.id == original.id
                    ? p.withStatus(PaymentStatus.reversed)
                    : p,
              ),
            )
          : null,
    );
  }

  @override
  Future<void> edit(Transaction original, TransactionDraft draft) async =>
      _replace(original, (row) => draft.post(row.id, previous: row));
  @override
  Future<void> reverse(Transaction original) async =>
      _replace(original, (row) => row.reverse());
  @override
  Future<void> setBudget(
    MonetaryAmount limit,
    Map<String, MonetaryAmount> allocations,
  ) async {
    if (limit.minor <= 0 ||
        allocations.keys.any(
          (k) => !transactionCategories[TransactionType.expense]!.contains(k),
        )) {
      throw ArgumentError('Invalid monthly budget');
    }
    _commit(
      _entries,
      period: Budget(
        profile.id,
        limit,
        _period.start,
        _period.end,
        allocations: allocations,
      ),
    );
  }

  @override
  Future<void> archiveBudget() async {
    if (!_period.active) throw StateError('Already archived');
    _commit(
      _entries,
      period: Budget(
        profile.id,
        MonetaryAmount(0),
        _period.start,
        _period.end,
        active: false,
      ),
      plan: _plan.update(
        archivedLimits: [
          ..._plan.archivedLimits,
          ArchivedBudget(_period.start, _period.limit, _period.allocations),
        ],
      ),
    );
  }

  @override
  Future<void> saveBill(BillOccurrence bill, {bool edit = false}) async {
    final exists = _bills.any((b) => b.id == bill.id);
    if (exists != edit ||
        bill.id.contains('+') && !edit ||
        _plan.payments.any(
          (p) =>
              p.billId == bill.id &&
              p.status != PaymentStatus.cancelled &&
              p.status != PaymentStatus.failed,
        )) {
      throw StateError('Bill is locked');
    }
    _commit(_entries, bills: [..._bills.where((b) => b.id != bill.id), bill]);
  }

  @override
  Future<void> saveGoal(SavingsGoal goal) async {
    final old = _plan.goals.where((g) => g.id == goal.id).firstOrNull;
    if (old?.archived == true || goal.saved.minor != (old?.saved.minor ?? 0)) {
      throw StateError('Goal changed');
    }
    _commit(
      _entries,
      plan: _plan.update(
        goals: [..._plan.goals.where((g) => g.id != goal.id), goal],
      ),
    );
  }

  @override
  Future<void> contribute(String goalId, MonetaryAmount amount) async {
    final goal = _plan.goals.singleWhere((g) => g.id == goalId && !g.archived);
    final data = _validate(_entries);
    if (amount.minor <= 0 ||
        amount.minor > goal.remaining.minor ||
        amount.minor >
            (data.totalBalance - _plan.earmarked - data.reserved).minor) {
      throw ArgumentError('Exceeds available funds or remaining target');
    }
    final updated = SavingsGoal(
      goal.id,
      goal.name,
      goal.target,
      goal.deadline,
      saved: goal.saved + amount,
    );
    _commit(
      _entries,
      plan: _plan.update(
        goals: _plan.goals.map((g) => g.id == goalId ? updated : g),
      ),
    );
  }

  @override
  Future<void> addPolicy(Policy policy) async {
    if (_plan.policies.any(
      (p) => p.number == policy.number && p.provider == policy.provider,
    )) {
      throw StateError('Duplicate policy');
    }
    _commit(
      _entries,
      plan: _plan.update(policies: [..._plan.policies, policy]),
    );
  }

  @override
  Future<void> review(Payment payment) async {
    if (payment.status != PaymentStatus.pending ||
        !_accounts.any((a) => a.id == payment.account) ||
        _plan.payments.any((p) => p.id == payment.id) ||
        _entries.any((t) => t.id == payment.id)) {
      throw StateError('Invalid payment');
    }
    if (payment.billId case final id?) {
      final bill = _bills.singleWhere((b) => b.id == id);
      if (bill.amount != payment.amount ||
          _validate(_entries).paid(id) ||
          _plan.payments.any(
            (p) => p.billId == id && p.status == PaymentStatus.pending,
          )) {
        throw StateError('Already settled or under review');
      }
    }
    _commit(
      _entries,
      plan: _plan.update(payments: [payment, ..._plan.payments]),
    );
  }

  @override
  Future<void> resolve(String id, {bool cancel = false}) async {
    final p = _plan.payments.singleWhere(
      (p) => p.id == id && p.status == PaymentStatus.pending,
    );
    final data = _validate(_entries);
    final status = cancel
        ? PaymentStatus.cancelled
        : data.balances[p.account]!.minor < p.amount.minor
        ? PaymentStatus.failed
        : PaymentStatus.successful;
    final plan = _plan.update(
      payments: _plan.payments.map(
        (row) => row.id == id ? p.withStatus(status) : row,
      ),
    );
    if (status != PaymentStatus.successful) {
      _commit(_entries, plan: plan);
      return;
    }
    final bills = [..._bills];
    if (p.billId case final billId?) {
      final bill = bills.singleWhere((b) => b.id == billId);
      if (bill.frequency != Frequency.once) {
        final next = bill.next();
        if (!bills.any((b) => b.id == next.id)) bills.add(next);
      }
    }
    final tx = Transaction(
      id: id,
      accountId: p.account,
      type: TransactionType.expense,
      amount: p.amount,
      date: DateTime.now(),
      title: p.description,
      merchant: p.recipient,
      category: p.billId == null ? 'Other' : 'Utilities',
      source: p.billId == null
          ? TransactionSource.payment
          : TransactionSource.recurring,
      occurrenceId: p.billId,
    );
    _commit([..._entries, tx], bills: bills, plan: plan);
  }
}
