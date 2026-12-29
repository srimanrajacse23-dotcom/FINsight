import '../../auth/api_client.dart';
import '../domain/tools.dart';
import '../domain/work.dart';
import '../domain/profile.dart';

class PlannerRepository {
  PlannerRepository(this.api);
  Future<GoldQuote?> market() async {
    final q = await api.call('market/gold');
    if (q['status'] == 'unavailable') return null;
    return (
      price: q['price'] as int,
      asOf: DateTime.parse(q['asOf']),
      stale: q['status'] != 'recent',
    );
  }

  final ApiClient api;
  Future<PlanBook> load(ProfileType profile) async {
    final result = await api.call('planner/${profile.name}');
    final g = result['gold'] as Json;
    return (
      worth: [
        for (final v in result['worth'] ?? [])
          (
            day: v['day'] as String,
            assets: v['assets'] as int,
            debts: v['debts'] as int,
            cash: v['cash'] as int,
          ),
      ],
      gold: (
        mg: g['mg'] as int,
        price: g['price'] as int,
        cost: g['cost'] as int,
        value: g['value'] as int,
        realised: g['realised'] as int,
        updated: DateTime.tryParse(g['updated'] ?? ''),
      ),
      items: [
        for (final r in result['items'])
          PlanItem(
            r['id'],
            r['kind'],
            r['name'],
            r['due'],
            r['amount'] ?? 0,
            r['paid'],
            r['expenses'],
            r['units'] ?? 0,
            r['hours'] ?? 0,
            r['closed'],
            r['cost'] ?? 0,
          ),
      ],
      activity: [
        for (final r in result['activity'])
          (
            kind: r['kind'] as String,
            label: [
              r['day'],
              r['kind'],
              if (r['name'] != null) r['name'],
              if (r['mg'] != null) grams(r['mg']),
              if (r['units'] != null) "${r['units']} units",
              if (r['amount'] != null) workMoney(r['amount']),
              if (r['price'] != null)
                "${workMoney(r['price'])} / ${profile == ProfileType.personal ? 'g' : 'unit'}",
            ].join(' · '),
          ),
      ],
    );
  }

  Future<void> record(
    ProfileType profile,
    String id,
    String kind, {
    String? name,
    String? due,
    String? parent,
    int? price,
    int? mg,
    int? amount,
    int? hours,
    int? units,
    int? cost,
    int? assets,
    int? debts,
    int? cash,
  }) async {
    await api.call(
      'planner/${profile.name}',
      method: 'POST',
      body: {
        'id': id,
        'kind': kind,
        'name': ?name,
        'due': ?due,
        'parent': ?parent,
        'price': ?price,
        'mg': ?mg,
        'amount': ?amount,
        'hours': ?hours,
        'units': ?units,
        'cost': ?cost,
        'cash': ?cash,
        'assets': ?assets,
        'debts': ?debts,
      },
    );
  }

  Future<List<CalendarEntry>> calendar() async {
    final r = await api.call('schedule/calendar');
    return [
      for (final b in r['bills'])
        (
          id: b['id'] as String,
          name: b['name'] as String,
          due: DateTime.parse(b['due']).toLocal(),
          amount: b['amount'] as int,
          frequency: b['frequency'] as String,
          paused: b['status'] == 'paused',
        ),
    ];
  }

  Future<void> schedule(String id, String action) async {
    await api.call('schedule/$id/$action', method: 'POST');
  }

  Future<void> renew(
    String id,
    DateTime renewal,
    DateTime expiry,
    int premium,
  ) async {
    await api.call(
      'insurance/$id/renew',
      method: 'POST',
      body: {
        'renewal': renewal.toUtc().toIso8601String(),
        'expiry': expiry.toUtc().toIso8601String(),
        'premium': premium,
      },
    );
  }

  Future<void> premium(String id) async {
    await api.call('insurance/$id/premium', method: 'POST');
  }
}

extension SavedGoldPrices on PlannerRepository {
  Future<List<({DateTime time, int price, String kind})>> prices() async {
    final raw = await api.call('continuity/gold');
    return [
      for (final e in raw['prices'] as List)
        (
          time: DateTime.parse(e['time']).toLocal(),
          price: e['price'] as int,
          kind: e['kind'] as String,
        ),
    ];
  }
}
