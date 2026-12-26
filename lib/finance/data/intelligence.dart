import '../../auth/api_client.dart';
import '../domain/money.dart';

typedef Reading = ({String label, int amount, String detail});
typedef Finding = ({
  String id,
  String title,
  String text,
  String action,
  String context,
  String level,
  bool saved,
});
typedef Scenario = ({
  String verdict,
  String reason,
  Map<String, String> values,
});

String rupees(int? n) =>
    n == null ? 'Unavailable' : formatRupees(MonetaryAmount(n));
String percent(int? bp) => bp == null
    ? '—'
    : '${bp < 0 ? '−' : ''}${bp.abs() ~/ 100}.${(bp.abs() % 100).toString().padLeft(2, '0')}%';
String _change(Json v) =>
    "${v['direction']} · ${rupees(v['change'])}${v['basis_points'] == null ? ' · no positive baseline' : ' · ${percent(v['basis_points'])}'}";

class IntelligenceRepository {
  IntelligenceRepository(this.client);
  final ApiClient client;
  Future<Report> overview(String filter) async =>
      Report.decode(await client.call('analytics/overview?period=$filter'));
  Future<void> mark(String id, String action) async {
    await client.call('intelligence/insights/$id/$action', method: 'POST');
  }

  Future<Backtest> backtest() async =>
      Backtest(await client.call('analytics/backtest'));
  Future<({String answer, String? topic, String? followUp})> askLocal(
    String question,
    String? previous,
  ) async {
    final r = await client.call(
      'coach/query',
      method: 'POST',
      body: {'question': question, 'local_ai': true, 'previous': previous},
    );
    return (
      answer: [
        r['answer'],
        r['explanation'],
        r['source'],
      ].whereType<String>().join('\n\n'),
      topic: r['topic'] as String?,
      followUp: r['follow_up'] as String?,
    );
  }

  Future<String> ask(String question) async => (await client.call(
    'coach/query',
    method: 'POST',
    body: {'question': question},
  ))['answer'];
  Future<Scenario> simulate(String kind, MonetaryAmount amount) async {
    final data = await client.call(
      'what-if/simulate',
      method: 'POST',
      body: {'kind': kind, 'amount': amount.minor},
    );
    return (
      verdict: data['verdict'] as String,
      reason: data['reason'] as String,
      values: (data['values'] as Json).map((k, v) => MapEntry(k, rupees(v))),
    );
  }
}

class Report {
  late final String range, prior, net, summary, extremes, method, estimate;
  late final bool empty;
  int? score;
  final factors = <String>[];
  final findings = <Finding>[];
  final series = <String, List<Reading>>{};
  final forecast = <String, String>{};
  final allocation = <String, String>{};
  final distribution = <MapEntry<String, MonetaryAmount>>[];
  Report.decode(Json data) {
    range = "${data['start']} – ${data['end']}";
    prior =
        "Compared with ${data['prior']} through the day before ${data['start']}";
    final s = data['summary'];
    empty = s['count'] == 0;
    net = rupees(s['net']);
    summary =
        "Income ${rupees(s['income'])}  ·  Expenses ${rupees(s['expenses'])}\nSavings rate ${percent(s['savings_rate'])}";
    extremes =
        "Highest · ${data['highest'] ?? '—'}     Lowest · ${data['lowest'] ?? '—'}";
    List<Json> rows(String key) => (data[key] as List).cast<Json>();
    series['Income vs expenses'] = [
      for (final (key, label) in const [
        ('income', 'Income'),
        ('expenses', 'Expenses'),
        ('net', 'Net cash flow'),
      ])
        (
          label: label,
          amount: s[key] as int,
          detail:
              "Prior ${rupees(data['previous'][key])} · ${_change(data['comparisons'][key])}",
        ),
    ];
    for (final r in rows('categories')) {
      if (r['value'] != 0) {
        distribution.add(MapEntry(r['label'], MonetaryAmount(r['value'])));
      }
      if (r['limit'] != null) {
        allocation[r['label']] =
            "${percent(r['used'])} used of ${rupees(r['limit'])} · ${rupees(r['left'])} left";
      }
    }
    for (final (label, key) in const [
      ('Categories', 'categories'),
      ('Merchants', 'merchants'),
      ('Daily spending', 'calendar'),
      ('Largest purchases', 'largest'),
    ]) {
      series[label] = [
        for (final r in rows(key))
          (
            label: r['label'] as String,
            amount: r['value'] as int,
            detail: [
              if (r['count'] != null)
                "${r['count']} ${r['count'] == 1 ? 'purchase' : 'purchases'} · gross average ${rupees(r['average'])}",
              if (r['share'] != null) "${percent(r['share'])} share",
              if (r['previous'] != null)
                "Prior ${rupees(r['previous'])} · ${_change(r)}",
            ].join('\n'),
          ),
      ];
    }
    series['Monthly cash flow'] = [
      for (final m in rows('months').reversed)
        if (m['count'] > 0)
          (
            label: m['label'] as String,
            amount: m['net'] as int,
            detail:
                "Income ${rupees(m['income'])} · Expenses ${rupees(m['expenses'])}\nSavings rate ${percent(m['savings_rate'])}${m['limit'] == null ? '' : ' · Budget ${rupees(m['limit'])}'}",
          ),
    ];
    for (final (key, label) in const [
      ('averages', 'Average spending'),
      ('classification', 'Spending mix'),
    ]) {
      series[label] = [
        for (final e in (data[key] as Json).entries)
          (label: e.key, amount: e.value as int, detail: ''),
      ];
    }
    final f = data['forecast'];
    estimate = f == null
        ? ''
        : rupees(f['estimates']['Monthly expenses']?['value']);
    method = f == null
        ? ''
        : "Through ${f['through']} · ${f['confidence']} confidence\n${f['explanation']}\nPrior spending · ${(f['history'] as List).map((h) => rupees(h['expenses'])).join(' / ')}";
    if (f != null) {
      for (final entry in rows('commitments')) {
        forecast["Due ${entry['day']} · ${entry['label']}"] = rupees(
          entry['value'],
        );
      }
      for (final group in ['estimates', 'categories']) {
        for (final e in (f[group] as Json).entries) {
          final v = e.value;
          forecast[group == 'categories' ? 'Category · ${e.key}' : e.key] =
              "${rupees(v['value'])}   (${rupees(v['low'])} to ${rupees(v['high'])})";
        }
      }
      score = data['health']['score'];
      for (final r in data['health']['factors']) {
        factors.add(
          "${r['label']} · ${r['value']}/100\n${r['why']} ${r['tip']}",
        );
      }
      factors.add(data['health']['method']);
      if (data['limit'] != null) {
        allocation['Overall'] =
            "${rupees(data['remaining'])} left of ${rupees(data['limit'])}";
      }
      for (final i in rows('insights')) {
        findings.add((
          id: i['id'] as String,
          title: i['title'] as String,
          text: i['description'] as String,
          action: i['action'] as String,
          context:
              "${i['start']} – ${i['end']} · ${i['confidence']} confidence",
          level: i['level'] as String,
          saved: i['saved'] as bool,
        ));
      }
    }
  }
}

class Backtest {
  final String conclusion;
  final int paired, skipped;
  final String coverage;
  final models = <(String, String, String)>[];
  final months = <(String, String)>[];
  Backtest(Json data)
    : conclusion = data['conclusion'],
      paired = data['paired'],
      skipped = data['skipped'],
      coverage = percent(data['coverage']) {
    for (final m in data['metrics']) {
      models.add((
        m['name'] as String,
        rupees(m['mae']),
        "RMSE ${rupees(m['rmse'])}   ·   Bias ${rupees(m['bias'])}   ·   WAPE ${percent(m['wape'])}",
      ));
    }
    for (final f in (data['folds'] as List).reversed) {
      months.add((
        (f['month'] as String).substring(0, 7),
        [
          "Actual   ${rupees(f['actual'])}",
          for (final e in (f['predictions'] as Json).entries)
            "${e.key}   ${rupees(e.value)}",
          "Rolling range   ${rupees(f['low'])} – ${rupees(f['high'])}",
          "Earlier training examples   ${f['training_months']}",
        ].join('\n'),
      ));
    }
  }
}
