import '../../auth/api_client.dart';
import '../domain/business.dart';

class BusinessRepository {
  BusinessRepository(this.api);
  final ApiClient api;
  Future<BusinessBooks> load() async {
    final r = await api.call('business/books');
    return BusinessBooks(
      today: r['today'],
      owner: r['owner'],
      matched: r['matched'],
      errors: List<String>.from(r['errors']),
      parties: [
        for (final p in r['parties'])
          (
            id: p['id'] as String,
            kind: p['kind'] as String,
            name: p['name'] as String,
            contact: p['contact'] as String?,
          ),
      ],
      documents: [
        for (final d in r['documents'])
          (
            id: d['id'] as String,
            party: d['party'] as String?,
            name: d['name'] as String,
            number: d['number'] as String,
            issued: d['issued'] as String?,
            due: d['due'] as String,
            kind: d['kind'] as String,
            amount: d['amount'] as int,
            paid: d['paid'] as int,
            remaining: d['remaining'] as int,
            breakdown: List<String>.from(d['breakdown'] ?? []),
            credited: d['credited'] as int,
            history: <History>[
              for (final h in d['history'])
                (
                  id: h['id'] as String,
                  day: h['day'] as String,
                  kind: h['kind'] as String,
                  method: h['method'] as String?,
                  reference: h['reference'] as String?,
                  amount: h['amount'] as int?,
                  reason: h['name'] as String?,
                ),
            ],
          ),
      ],
      trial: [
        for (final a in r['trial'])
          (
            account: a['account'] as String,
            debit: a['debit'] as int,
            credit: a['credit'] as int,
            balance: a['balance'] as int,
          ),
      ],
      journal: [
        for (final j in r['journal'])
          (
            day: j['day'] as String,
            label: j['label'] as String,
            debit: j['debit'] as String,
            credit: j['credit'] as String,
            amount: j['amount'] as int,
          ),
      ],
      months: [
        for (final m in (r['months'] as Json).entries)
          (
            month: m.key,
            revenue: (m.value['revenue'] ?? 0) as int,
            expenses: (m.value['expenses'] ?? 0) as int,
          ),
      ],
    );
  }

  Future<void> record(String kind, String id, Json fields) async {
    await api.call(
      ['invoice', 'payable', 'collect', 'pay'].contains(kind)
          ? 'planner/business'
          : 'business/events',
      method: 'POST',
      body: {'kind': kind, 'id': id, ...fields},
    );
  }

  Future<String> request(Document d) async =>
      (await api.call(
            'wallet/receive',
            method: 'POST',
            body: {
              'profile': 'business',
              'invoice': d.id,
              'amount': d.remaining,
              'note': d.number,
            },
          ))['code']
          as String;
}
