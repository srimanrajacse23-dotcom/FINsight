import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finsight/features/insights/reports.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/domain/scenarios.dart';
import 'package:finsight/finance/domain/work.dart';

void main() {
  final months = <MonthFlow>[
    for (final n in [100000, 500, 400, 300, 200, 100])
      (month: 'm', incoming: n, outgoing: 100, net: n - 100),
  ];
  test('Trend extrapolates completed months, floors negative values and ignores current activity', () {
    final s = Scenario.from(months)!;
    expect(s.method, Estimate.trend);
    expect(s.net(0, 0), 500);
    expect(s.net(-20, 20), 360);
    expect(s.errors[Estimate.trend], 0);
    expect(Estimate.trend.fit(0, 100, 200), 0);
  });
  for (final p in ProfileType.values) {
    testWidgets('Offline scenario stress preview for ${p.name}', (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                ScenarioExplorer((
                  profile: p,
                  months: months,
                  forecastIncome: null,
                  forecastExpenses: null,
                )),
              ],
            ),
          ),
        ),
      );
      await t.tap(find.text('Cash flow scenarios'));
      await t.pumpAndSettle();
      expect(find.textContaining('Net after a shortfall'), findsOneWidget);
      expect(find.byType(Slider), findsNWidgets(2));
    });
  }
}
