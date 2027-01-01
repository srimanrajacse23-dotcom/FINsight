import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finsight/features/insights/centre.dart';
import 'package:finsight/features/insights/month_board.dart';
import 'package:finsight/finance/domain/centre.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/state/centre.dart';

void main() {
  testWidgets('Leap day filters the schedule and All dates restores it', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(400, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    const p = ProfileType.personal;
    Notice event(String day, String title) => (
      id: title,
      day: day,
      kind: 'bill',
      title: title,
      detail: 'Due',
      amount: 15000,
      read: false,
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          centreProvider.overrideWith(
            (ref, profile) async => (
              today: '2024-02-27',
              calendar: [
                event('2024-02-29', 'Rent'),
                event('2024-02-29', 'Electricity'),
                event('2024-04-01', 'Phone'),
              ],
              alerts: <Notice>[],
              coach: <Answer>[],
              report: (
                profile: p,
                months: const <Never>[],
                forecastIncome: null,
                forecastExpenses: null,
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: MoneyCentre(p)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Phone'), findsOneWidget);
    await t.tap(find.text('29'));
    await t.pumpAndSettle();
    expect(find.text('Rent'), findsOneWidget);
    expect(find.text('Electricity'), findsOneWidget);
    expect(find.text('Phone'), findsNothing);
    await t.tap(find.byTooltip('Next month'));
    await t.pumpAndSettle();
    expect(find.textContaining('No entries this month'), findsOneWidget);
    await t.tap(find.text('All dates'));
    await t.pumpAndSettle();
    expect(find.text('Phone'), findsOneWidget);
  });
  testWidgets(
    'Large text uses scheduled dates and reduced motion crosses years',
    (t) async {
      DateTime? next;
      String? selected;
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                textScaler: TextScaler.linear(1.8),
                disableAnimations: true,
              ),
              child: SingleChildScrollView(
                child: SizedBox(
                  width: 280,
                  child: MonthBoard(
                    month: DateTime(2026, 12),
                    today: '2026-12-01',
                    counts: const {'2026-12-30': 4},
                    selected: null,
                    onSelect: (v) => selected = v,
                    onMove: (v) => next = v,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('30'));
      expect(selected, '2026-12-30');
      await t.tap(find.byTooltip('Next month'));
      await t.pumpAndSettle();
      expect(next, DateTime(2027, 1));
      expect(t.takeException(), isNull);
    },
  );
}
