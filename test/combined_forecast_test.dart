import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/domain/centre.dart';
import 'package:finsight/features/insights/reports.dart';

void main() {
  final rows = <ProfileReport>[
    for (final profile in ProfileType.values)
      (
        profile: profile,
        months: [],
        forecastIncome: profile == ProfileType.business ? null : 101,
        forecastExpenses: 50,
      ),
  ];
  test(
    'forecast excludes missing history, rounds once and bounds web totals',
    () {
      expect(combinedForecast(rows, 3, 50), (
        income: 455,
        expenses: 450,
        net: 5,
        count: 3,
      ));
      expect(combinedForecast(rows, 1, 100)?.net, -150);
      expect(combinedForecast([], 1, 0), isNull);
      expect(
        combinedForecast(
          [
            (
              profile: ProfileType.personal,
              months: [],
              forecastIncome: 9007199254740991,
              forecastExpenses: 0,
            ),
          ],
          12,
          0,
        ),
        isNull,
      );
    },
  );
  testWidgets(
    'narrow layout and large text allow changing profiles and period',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: SizedBox(
                width: 300,
                child: SingleChildScrollView(child: ForecastPanel(rows)),
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('3 · Profiles included'), findsOneWidget);
      await tester.tap(find.text('Personal'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2 · Profiles included'), findsOneWidget);
      await tester.ensureVisible(find.text('12 months'));
      await tester.tap(find.text('12 months'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
