import 'work.dart';

enum Estimate {
  average('Mean'),
  recent('Recent weighted'),
  median('Median'),
  trend('Linear trend');

  const Estimate(this.label);
  final String label;
  int fit(int a, int b, int c) => switch (this) {
    average => (a + b + c + 1) ~/ 3,
    recent => (3 * a + 2 * b + c + 3) ~/ 6,
    // Least-squares extrapolation one step beyond the last three months.
    trend => ((4 * a + b - 2 * c + 1) ~/ 3).clamp(0, 9007199254740991).toInt(),
    median => ([a, b, c]..sort())[1],
  };
}

class Scenario {
  Scenario._(
    this.incoming,
    this.outgoing,
    this.method,
    this.errors,
    this.count,
  );
  final int incoming, outgoing, count;
  final Estimate method;
  final Map<Estimate, int> errors;
  int net(int revenueChange, int spendingChange) {
    int adjust(int value, int change) =>
        value ~/ 100 * (100 + change) +
        (value % 100 * (100 + change) + 50) ~/ 100;
    return adjust(incoming, revenueChange) - adjust(outgoing, spendingChange);
  }

  // Newest first. Index zero is still in progress.
  static Scenario? from(List<MonthFlow> rows) {
    bool active(MonthFlow m) => m.incoming != 0 || m.outgoing != 0;
    bool usable(int i) =>
        i + 3 < rows.length && rows.skip(i + 1).take(3).every(active);
    if (!usable(0)) return null;
    (int, int) fit(Estimate method, int i) {
      final a = rows[i + 1], b = rows[i + 2], c = rows[i + 3];
      return (
        method.fit(a.incoming, b.incoming, c.incoming),
        method.fit(a.outgoing, b.outgoing, c.outgoing),
      );
    }

    final totals = {for (final m in Estimate.values) m: 0};
    int count = 0;
    for (int i = 1; i + 3 < rows.length; i++) {
      if (!active(rows[i]) || !usable(i)) continue;
      count++;
      for (final m in Estimate.values) {
        final (income, cost) = fit(m, i);
        totals[m] = totals[m]! + (rows[i].net - income + cost).abs();
      }
    }
    final best = totals.keys.reduce((a, b) => totals[a]! <= totals[b]! ? a : b);
    final (income, cost) = fit(best, 0);
    return Scenario._(income, cost, best, {
      if (count > 0)
        for (final m in totals.keys) m: (totals[m]! + count ~/ 2) ~/ count,
    }, count);
  }
}
