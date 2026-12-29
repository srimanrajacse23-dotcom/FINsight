import 'dart:convert';

import '../domain/statement.dart';

import '../../auth/api_client.dart';
import '../domain/ledger.dart';
import '../domain/money.dart';
import '../domain/planning.dart';
import '../domain/profile.dart';
import '../domain/repositories.dart';
import '../domain/transactions.dart';

DateTime _instant(String value) => DateTime.parse(value).toUtc();
String _date(DateTime value) => value.toUtc().toIso8601String();

class RemoteRepository
    implements
        FinanceRepository,
        StatementRepository,
        HistoryRepository,
        PaymentHistoryRepository {
  RemoteRepository(this.api)
    : profile = FinancialProfile(
        api.user!['id'],
        api.user!['id'],
        ProfileType.personal,
      );
  final ApiClient api;
  @override
  final FinancialProfile profile;
  @override
  bool get isDemo => false;
  final _ids = <String, String>{};
  final _goals = <String>{};
  String? _budget;
  Future<Json> _write(String path, [Json? body, String method = 'POST']) =>
      api.call(path, method: method, body: body);
  BillOccurrence _bill(Json b) => BillOccurrence(
    b['id'],
    profile.id,
    MonetaryAmount(b['amount']),
    _instant(b['due']),
    name: b['name'],
    frequency: Frequency.values.byName(b['frequency']),
    anchor: b['anchor'],
    hasSuccessor: b['has_successor'] == true,
    pendingId: b['pending_id'],
  );
  @override
  Future<List<BillOccurrence>> schedulePage(String version, int offset) async {
    final path = Uri(
      path: 'history/schedules',
      queryParameters: {'version': version, 'offset': '$offset'},
    );
    final data = await api.call(path.toString());
    return (data['bills'] as List).cast<Json>().map(_bill).toList();
  }

  @override
  Future<void> transfer(
    String id,
    String source,
    String destination,
    MonetaryAmount amount,
    String note,
    DateTime date,
  ) async {
    final row = await api.call(
      'transactions',
      method: 'POST',
      body: {
        'id': id,
        'account': _ids[source]!,
        'destination': _ids[destination]!,
        'kind': 'transfer',
        'amount': amount.minor,
        'description': note,
        'category': 'Transfer',
        'date': _date(date),
      },
    );
    if (row['id'] != id || row['status'] != 'posted') {
      throw StateError('Check Track for the transfer status.');
    }
  }

  @override
  Future<int> closingBalance(String account, String day) async =>
      (await api.call('reconcile/${_ids[account]!}?day=$day'))['total'] as int;
  @override
  Future<void> splitExpense(
    TransactionDraft draft,
    String requestId,
    String category,
    MonetaryAmount second,
  ) async {
    if (draft.type != TransactionType.expense ||
        second.minor <= 0 ||
        second.minor >= draft.amount.minor ||
        category == draft.category) {
      throw ArgumentError('Check split');
    }
    await api.call(
      'transactions/batch/add',
      method: 'POST',
      bodyList: [
        {
          ..._draft(draft),
          'id': requestId,
          'amount': draft.amount.minor - second.minor,
        },
        {
          ..._draft(draft),
          'id': '${requestId}_2',
          'amount': second.minor,
          'category': category,
        },
      ],
    );
  }

  @override
  Future<void> importRows(String account, List<ImportLine> rows) async {
    final key = _ids[account]!;
    await api.call(
      'transactions/batch/add',
      method: 'POST',
      bodyList: [
        for (final line in rows)
          {
            'id': 'stmt-${key}_${line.reference}',
            'kind': line.row.kind,
            'amount': line.row.amount,
            'description': line.description,
            'merchant': line.row.merchant,
            'category': line.row.category,
            'date': '${line.row.day}T00:00:00+05:30',
            'account': key,
          },
      ],
    );
  }

  Future<void> addAccount(
    String name,
    String kind,
    MonetaryAmount opening,
  ) async {
    await _write('accounts', {
      'name': name,
      'kind': kind,
      'opening': opening.minor,
    });
  }

  @override
  Future<FinancialSnapshot> snapshot() => _load(true);

  Transaction _entry(Json t, Map<String, String> names) {
    if (t['uid'] != null && t['uid'] != profile.ownerId) {
      throw StateError('Profile changed');
    }
    return Transaction(
      id: t['id'],
      accountId: names[t['account']]!,
      type: TransactionType.values.byName(t['kind']),
      amount: MonetaryAmount(t['amount']),
      date: _instant(t['date']),
      title: t['description'],
      category: t['category'],
      merchant: t['merchant'],
      revision: t['revision'],
      destinationId: names[t['destination']],
      expenseId: t['expense'],
      occurrenceId: t['bill'],
      source: TransactionSource.values.byName(t['source']),
      status: TransactionStatus.values.byName(t['status']),
    );
  }

  Map<String, String> get _names => {
    for (final e in _ids.entries) e.value: e.key,
  };

  @override
  Future<TransactionPage> searchHistory(
    TransactionQuery query,
    int offset,
    String version,
  ) async {
    final names = _names;
    final result = await _write('history/search', {
      'version': version,
      'term': query.search.trim(),
      'offset': offset,
      'oldest': query.oldest,
      'kind': query.type?.name,
      'category': query.category,
      if (query.accountId != null) 'account': _ids[query.accountId]!,
      if (query.from != null) 'start': _date(query.from!),
      if (query.until != null) 'end': _date(query.until!),
    });
    return (
      rows: (result['transactions'] as List)
          .cast<Json>()
          .map((t) => _entry(t, names))
          .toList(),
      more: result['more'] == true,
      total: result['total'] as int?,
    );
  }

  Future<FinancialSnapshot> _load(bool compact) async {
    final data = await api.call(
      compact
          ? 'snapshot?compact=true&paged=true&lean=true&schedules=true'
          : 'snapshot',
    );
    if (data['uid'] != profile.ownerId) throw StateError('Profile changed');
    final uid = profile.id;
    List<Json> rows(String key) => (data[key] as List).cast<Json>();
    final names = {
      for (final a in rows('accounts')) a['id'] as String: a['name'] as String,
    };
    final transactions = <Transaction>[];
    void append(List raw) =>
        transactions.addAll(raw.cast<Json>().map((t) => _entry(t, names)));
    append(data.remove('transactions') as List);
    var more = data['more'] == true;
    while (more) {
      final page = await api.call(
        'snapshot/history?offset=${transactions.length}',
      );
      if (page['version'] != data['version'] ||
          (page['transactions'] as List).isEmpty) {
        throw StateError('Activity changed. Refresh the ledger.');
      }
      append(page['transactions'] as List);
      more = page['more'] == true;
    }
    _ids
      ..clear()
      ..addEntries(names.entries.map((e) => MapEntry(e.value, e.key)));
    _goals
      ..clear()
      ..addAll(rows('goals').map((g) => g['id'] as String));
    final start = _instant(data['start']), end = _instant(data['end']);
    final current = rows('budgets')
        .where((b) => b['status'] == 'active' && _instant(b['start']) == start)
        .firstOrNull;
    _budget = current?['id'];
    Map<String, MonetaryAmount> allocations(Json b) =>
        (b['allocations'] as Json).map(
          (k, v) => MapEntry(k, MonetaryAmount(v)),
        );
    final schedule = data['schedule'] as Json?;
    final facts = data['summary'] as Json?;
    final result = FinancialSnapshot.calculate(
      summary: facts == null
          ? null
          : LedgerSummary(
              version: data['version'],
              balances: Map.unmodifiable(
                (facts['balances'] as Json).map(
                  (k, v) => MapEntry(names[k]!, MonetaryAmount(v)),
                ),
              ),
              months: List.unmodifiable(
                (facts['months'] as List).cast<Json>().map(
                  (m) => Map<String, MonetaryAmount>.unmodifiable(
                    m.map((k, v) => MapEntry(k, MonetaryAmount(v))),
                  ),
                ),
              ),
              income: MonetaryAmount(facts['income']),
              settled: Set.unmodifiable((facts['paid'] as List).cast<String>()),
              categories: List.unmodifiable(
                (facts['categories'] as List).cast<String>(),
              ),
              unusual: facts['unusual'],
            ),
      profile: profile,
      accounts: [
        for (final a in rows('accounts'))
          FinancialAccount(
            a['name'],
            uid,
            AccountType.values.byName(a['kind']),
            MonetaryAmount(a['opening']),
          ),
      ],
      transactions: transactions,
      period: Budget(
        uid,
        MonetaryAmount(current?['amount'] ?? 0),
        start,
        end,
        active: current != null,
        allocations: current == null ? {} : allocations(current),
      ),
      bills: rows('bills').map(_bill).toList(),
      scheduleSummary: schedule == null
          ? null
          : (
              total: schedule['total'] as int,
              version: schedule['version'] as String,
              reserved: MonetaryAmount(schedule['reserved']),
            ),
      plan: PlanRecords(
        paymentVersion: data['payment_version'],
        archivedLimits: [
          for (final b in rows('budgets'))
            if (b['status'] == 'archived')
              ArchivedBudget(
                _instant(b['start']),
                MonetaryAmount(b['amount']),
                allocations(b),
              ),
        ],
        goals: [
          for (final g in rows('goals'))
            SavingsGoal(
              g['id'],
              g['name'],
              MonetaryAmount(g['target']),
              _instant(g['deadline']).toLocal(),
              saved: MonetaryAmount(g['saved']),
              archived: g['status'] == 'archived',
            ),
        ],
        payments: [for (final p in rows('payments')) _payment(p, names)],
        policies: [
          for (final p in rows('policies'))
            Policy(
              id: p["id"],
              provider: p['provider'],
              kind: p['kind'],
              number: '****${p['suffix']}',
              premium: MonetaryAmount(p['premium']),
              coverage: MonetaryAmount(p['coverage']),
              start: _instant(p['start']).toLocal(),
              renewal: _instant(p['renewal']).toLocal(),
              expiry: _instant(p['expiry']).toLocal(),
              documentId:
                  (data['attachments'] as List?)?.contains(p['id']) == true
                  ? p['id']
                  : null,
            ),
        ],
      ),
    );
    for (final a in rows('accounts')) {
      if (result.balances[a['name']]?.minor != a['balance']) {
        throw StateError('Account reconciliation failed');
      }
    }
    return result;
  }

  @override
  Future<List<FinancialAccount>> accounts() async =>
      (await snapshot()).accounts;
  @override
  Future<List<Transaction>> transactions({
    TransactionQuery query = const TransactionQuery(),
  }) async => query.apply((await _load(false)).history);
  @override
  Future<Transaction> transaction(String id) async {
    if (_ids.isEmpty) await snapshot();
    return _entry(
      await api.call('transactions/${Uri.encodeComponent(id)}'),
      _names,
    );
  }

  @override
  Future<Budget> budget() async => (await snapshot()).period;
  @override
  Future<List<BillOccurrence>> bills() async => (await _load(false)).bills;
  String? localAccount(String id) =>
      _ids.entries.where((e) => e.value == id).firstOrNull?.key;
  Json encodeDraft(TransactionDraft d) => _draft(d);
  Json _draft(TransactionDraft d) => {
    'account': _ids[d.accountId],
    'amount': d.amount.minor,
    'kind': d.type.name,
    'description': d.description,
    'category': d.category,
    'merchant': d.merchant,
    'date': _date(d.date),
  };
  @override
  Future<void> create(
    TransactionDraft draft, {
    required String requestId,
  }) async {
    final values = {..._draft(draft), 'id': requestId};
    try {
      await _write('transactions', values);
    } on ConnectionFailure {
      // An acknowledgement can be lost after commit. Never invent a new ID.
      try {
        final saved = await api.call(
          'transactions/${Uri.encodeComponent(requestId)}',
        );
        if (saved['uid'] == profile.ownerId &&
            saved['status'] == 'posted' &&
            saved['source'] == 'manual' &&
            values.entries.every(
              (e) => e.key == 'date'
                  ? _instant(saved['date']) == draft.date.toUtc()
                  : saved[e.key] == e.value,
            )) {
          return;
        }
      } catch (_) {}
      throw StateError(
        'Save not confirmed. Keep this window open and retry with the same details.',
      );
    }
  }

  @override
  Future<void> edit(Transaction original, TransactionDraft draft) async {
    await _write('transactions/${original.id}', {
      ..._draft(draft),
      'revision': original.revision,
    }, 'PUT');
  }

  @override
  Future<void> reverse(Transaction original) async {
    await _write(
      'transactions/${original.id}/reverse?revision=${original.revision}',
    );
  }

  @override
  Future<void> setBudget(
    MonetaryAmount limit,
    Map<String, MonetaryAmount> allocations,
  ) async {
    await _write(_budget == null ? 'budgets' : 'budgets/$_budget', {
      'amount': limit.minor,
      'allocations': allocations.map((k, v) => MapEntry(k, v.minor)),
    }, _budget == null ? 'POST' : 'PUT');
  }

  @override
  Future<void> archiveBudget() async {
    await _write('budgets/$_budget/archive');
  }

  @override
  Future<void> saveBill(BillOccurrence b, {bool edit = false}) async {
    await _write(edit ? 'bills/${b.id}' : 'bills', {
      'name': b.name,
      'amount': b.amount.minor,
      'frequency': b.frequency.name,
      'due': _date(b.due),
    }, edit ? 'PUT' : 'POST');
  }

  @override
  Future<void> saveGoal(SavingsGoal g) async {
    if (g.archived) {
      await _write('goals/${g.id}/archive');
      return;
    }
    final edit = _goals.contains(g.id);
    await _write(edit ? 'goals/${g.id}' : 'goals', {
      'name': g.name,
      'target': g.target.minor,
      'deadline': _date(g.deadline),
    }, edit ? 'PUT' : 'POST');
  }

  @override
  Future<void> contribute(String goalId, MonetaryAmount amount) async {
    await _write('goals/$goalId/contribute', {'amount': amount.minor});
  }

  @override
  Future<void> addPolicy(Policy p) async {
    await _write('insurance', {
      'provider': p.provider,
      'kind': p.kind,
      'number': p.number,
      'premium': p.premium.minor,
      'coverage': p.coverage.minor,
      'start': _date(p.start),
      'renewal': _date(p.renewal),
      'expiry': _date(p.expiry),
      if (p.image != null) 'image': base64Encode(p.image!),
    });
  }

  Payment _payment(Json p, Map<String, String> names) {
    if (p['uid'] != null && p['uid'] != profile.ownerId) {
      throw StateError('Profile changed');
    }
    return Payment(
      p['id'],
      names[p['account']]!,
      p['recipient'],
      p['description'],
      MonetaryAmount(p['amount']),
      _instant(p['created']),
      billId: p['bill'],
      status: PaymentStatus.values.byName(p['status']),
      entryId: p['entry'],

      due: p['due'] == null ? null : _instant(p['due']),
      frequency: p['frequency'] == null
          ? null
          : Frequency.values.byName(p['frequency']),
    );
  }

  @override
  Future<PaymentPage> paymentPage(
    String version,
    int offset, {
    required bool billsOnly,
  }) async {
    final names = _names;
    final path = Uri(
      path: 'history/payments',
      queryParameters: {
        'version': version,
        'offset': '$offset',
        'bills_only': '$billsOnly',
      },
    );
    final result = await api.call(path.toString());
    return (
      rows: (result['payments'] as List)
          .cast<Json>()
          .map((p) => _payment(p, names))
          .toList(),
      total: result['total'] as int,
    );
  }

  @override
  Future<Payment> paymentDetails(String id) async {
    final row = await api.call('payments/${Uri.encodeComponent(id)}/review');
    final payment = _payment(row, _names);
    if (payment.id != id) {
      throw StateError('Payment changed');
    }
    return payment;
  }

  @override
  Future<void> review(Payment p) async {
    await _write('payments', {
      'id': p.id,
      'account': _ids[p.account],
      'amount': p.amount.minor,
      'recipient': p.recipient,
      'description': p.description,
      'bill': p.billId,
    });
  }

  @override
  Future<void> resolve(String id, {bool cancel = false}) async {
    await _write('payments/$id/${cancel ? 'cancel' : 'confirm'}');
  }
}
