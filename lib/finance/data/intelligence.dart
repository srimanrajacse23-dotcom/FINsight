import '../../auth/api_client.dart';
import '../domain/money.dart';
import '../domain/statement.dart';

typedef Evidence = ({String start, String end, String? category});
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
  Future<List<StatementRow>> export(
    ReportRange period,
    String? category,
  ) async {
    final path = Uri(
      path: 'analytics/export',
      queryParameters: {
        'start': period.start,
        'end': period.end,
        'category': ?category,
      },
    );
    final data = await client.call(path.toString());
    if (data['more'] != false) throw StateError('Incomplete report.');
    return [
      for (final row in data['items'])
        (
          day: row['day'] as String,
          kind: row['kind'] as String,
          category: row['category'] as String,
          merchant: (row['merchant'] ?? '') as String,
          amount: row['amount'] as int,
        ),
    ];
  }

  Future<Report> overview(String filter) async =>
      Report.decode(await client.call('analytics/overview?period=$filter'));
  Future<void> mark(String id, String action) async {
    await client.call('intelligence/insights/$id/$action', method: 'POST');
  }

  Future<int> removeHistory(String day, bool before) async =>
      (await client.call(
        'analytics/history/remove',
        method: 'POST',
        body: {'day': day, 'before': before, 'confirm': true},
      ))['removed'];
  Future<bool> capture() async =>
      (await client.call('analytics/history', method: 'POST'))['created'];
  Future<ReportPage> page(PageRequest request) async {
    final report = request.range;
    final query = {
      'page': request.index.toString(),
      if (report != null) ...{'start': report.start, 'end': report.end},
      if (request.category != null) 'category': request.category!,
    };
    final uri = Uri(
      path: report == null ? 'analytics/history' : 'analytics/entries',
      queryParameters: query,
    );
    return ReportPage(await client.call(uri.toString()), report == null);
  }

  Future<Backtest> backtest() async =>
      Backtest(await client.call('analytics/backtest'));
  Future<({String answer, String? topic, String? followUp, Evidence? evidence})>
  askLocal(
    String question,
    String? previous, {
    bool local = true,
    bool groq = false,
  }) async {
    final r = await client.call(
      'coach/query',
      method: 'POST',
      body: {
        'question': question,
        'local_ai': local,
        if (groq && local) 'groq': true,
        'previous': previous,
      },
    );
    final evidence = r['evidence'];
    return (
      evidence: evidence == null
          ? null
          : (
              start: evidence['start'] as String,
              end: evidence['end'] as String,
              category: evidence['category'] as String?,
            ),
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
  late final ReportRange dates;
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
    dates = (start: data["start"] as String, end: data["end"] as String);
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
  final points = <(String, int, int)>[];
  final ranges = <String>[];
  final calibration = <String>[];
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
    for (final r in data['ranges'] ?? []) {
      ranges.add(
        "${r['name']} · ${percent(r['coverage'])} inside\nMean width ${rupees(r['width'])} · Mean miss ${rupees(r['miss'])}",
      );
    }
    for (final c in data['calibration'] ?? []) {
      calibration.add(
        "${c['pattern']} · ${c['count']} months\n${percent(c['coverage'])} inside · ${c['below']} below · ${c['above']} above\nAverage range width ${rupees(c['width'])}",
      );
    }
    for (final m in data['metrics']) {
      models.add((
        m['name'] as String,
        rupees(m['mae']),
        "RMSE ${rupees(m['rmse'])}   ·   Bias ${rupees(m['bias'])}   ·   WAPE ${percent(m['wape'])}",
      ));
    }
    for (final f in (data['folds'] as List).reversed) {
      final prediction = f['predictions']['Rolling mean'];
      if (prediction is int) {
        points.add((
          (f['month'] as String).substring(0, 7),
          f['actual'] as int,
          prediction,
        ));
      }
      months.add((
        (f['month'] as String).substring(0, 7),
        [
          "Actual   ${rupees(f['actual'])}",
          for (final e in (f['predictions'] as Json).entries)
            "${e.key}   ${rupees(e.value)}",
          "Rolling range   ${rupees(f['low'])} – ${rupees(f['high'])}",
          if (f['trend_low'] != null)
            "Trend range   ${rupees(f['trend_low'])} – ${rupees(f['trend_high'])}",
          "Earlier training examples   ${f['training_months']}",
        ].join('\n'),
      ));
    }
  }
}

typedef ReportRange = ({String start, String end});
typedef PageRequest = ({ReportRange? range, String? category, int index});

class ReportPage {
  final bool more;
  final days = <String>[];
  String? cutoff, performance;
  final months = <String>[];
  final items = <(String, String)>[];
  ReportPage(Json data, bool history) : more = data['more'] {
    cutoff = data['cutoff'];
    final stats = data['performance'];
    if (history && stats != null) {
      for (final row in stats['months']) {
        months.add(
          "${row['day']} · ${row['inside'] ? 'Inside' : 'Outside'} range\nForecast ${rupees(row['forecast'])} · Actual ${rupees(row['actual'])}\nError ${rupees(row['error'])}",
        );
      }
      performance = months.isEmpty
          ? 'No forecasts from the last 12 closed months yet.'
          : "${months.length} of 12 closed months · ${percent(stats['coverage'])} inside range\nMean absolute error ${rupees(stats['mae'])}\nRMSE ${rupees(stats['rmse'])} · Bias ${rupees(stats['bias'])}";
    }
    for (final r in data['items']) {
      if (history) days.add(r['day'] as String);
      if (!history) {
        items.add((
          "${r['kind']} · ${rupees(r['amount'])}",
          [
            r['day'],
            r['category'],
            r['merchant'],
          ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
        ));
        continue;
      }
      final f = r['estimate'];
      items.add((
        "${r['day']} · Score ${r['score'] == null ? 'unavailable' : "${r['score']}/100"}",
        [
          if (f != null)
            "Forecast ${rupees(f['value'])}  (${rupees(f['low'])} – ${rupees(f['high'])})"
          else
            'Insufficient forecast history',
          "Spent ${rupees(r['spent'])} · Bills due ${rupees(r['bills'])}",
          if (r['actual'] == null)
            'Month still open'
          else
            "Actual ${rupees(r['actual'])}",
          if (r['error'] != null)
            "Forecast minus actual ${rupees(r['error'])} · ${r['inside'] ? 'Inside' : 'Outside'} range",
        ].join('\n'),
      ));
    }
  }
}
