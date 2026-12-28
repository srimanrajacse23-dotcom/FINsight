import '../../auth/api_client.dart';
import '../domain/life_plan.dart';
import '../domain/planning.dart';

String _day(DateTime date) => date.toIso8601String().split('T').first;

class LifePlanRepository {
  LifePlanRepository(this._api);
  final ApiClient _api;
  static const _base = 'personal-plan';

  Obligation _item(Json item) => (
    id: item['id'] as String,
    name: item['name'] as String,
    amount: item['amount'] as int,
    frequency: Frequency.values.byName(item['frequency']),
    due: DateTime.parse(item['due']),
    paused: item['paused'] == true,
    annual: item['annual'] == true,
    pending: item['pending'] as String?,
  );

  Future<PersonalPlan> get() async {
    final data = await _api.call(_base);
    return (
      debts: [
        for (final d in data['debts'])
          DebtPlan(
            id: d['id'],
            name: d['name'],
            outstanding: d['outstanding'],
            payment: d['payment'],
            rate: d['rate'],
            interest: d['interest'],
            count: d['count'],
            next: d['next'] == null ? null : _item(d['next']),
            stopped: d['stopped'],
          ),
      ],
      renewals: [for (final b in data['renewals']) _item(b)],
      suggestions: [
        for (final b in data['suggestions'])
          (
            name: b['name'] as String,
            amount: b['amount'] as int,
            frequency: Frequency.values.byName(b['frequency']),
            due: DateTime.parse(b['due']),
            history: (b['history'] as List).cast<String>(),
            evidence: b['evidence'] as String,
          ),
      ],
    );
  }

  Future<void> addDebt(
    String id,
    String name,
    int principal,
    int rate,
    int payment,
    DateTime due,
  ) async {
    await _api.call(
      '$_base/debts',
      method: 'POST',
      body: {
        'id': id,
        'name': name,
        'principal': principal,
        'rate': rate,
        'payment': payment,
        'due': _day(due),
      },
    );
  }

  Future<void> stopDebt(String id) async {
    await _api.call('$_base/debts/$id/stop', method: 'POST');
  }

  Future<void> subscribe(
    String id,
    String name,
    int amount,
    Frequency frequency,
    DateTime due, {
    String? evidence,
  }) async {
    await _api.call(
      '$_base/subscriptions',
      method: 'POST',
      body: {
        'id': id,
        'name': name,
        'amount': amount,
        'frequency': frequency.name,
        'due': _day(due),
        'evidence': ?evidence,
      },
    );
  }
}
