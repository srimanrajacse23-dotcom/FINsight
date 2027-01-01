import 'package:finsight/features/dashboard/flow_explorer.dart';
import 'package:finsight/features/dashboard/work_trend.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/domain/work.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const months = [
  (month: '2026-03', incoming: 45000, outgoing: 30000, net: 15000),
  (month: '2026-02', incoming: 10000, outgoing: 15000, net: -5000),
  (month: '2026-01', incoming: 0, outgoing: 0, net: 0),
];

void main() {
  for (final profile in ProfileType.values) {
    testWidgets('Compare monthly flows with large text · ${profile.name}', (
      t,
    ) async {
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
                  child: FlowExplorer(months, profile),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('Month to date'), findsOneWidget);
      expect(
        find.textContaining('operating costs'),
        profile == ProfileType.merchant ? findsOneWidget : findsNothing,
      );
      await t.ensureVisible(find.text('Feb'));
      await t.tap(find.text('Feb'));
      await t.pumpAndSettle();
      expect(find.text('Feb 2026'), findsOneWidget);
      expect(find.text(workMoney(-5000)), findsNWidgets(2));
      final out = find.widgetWithText(ChoiceChip, 'Money out');
      await t.ensureVisible(out);
      await t.tap(out);
      await t.pumpAndSettle();
      expect(find.text(workMoney(15000)), findsNWidgets(2));
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Hide work card values and target together', (t) async {
    final book = WorkBook(
      profile: ProfileType.business,
      today: '2026-03-20',
      daily: 0,
      months: months,
      entries: const [],
      target: 80000,
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(width: 320, child: WorkBalance(book)),
          ),
        ),
      ),
    );
    expect(find.text(book.goalStatus), findsOneWidget);
    await t.tap(find.byTooltip('Hide card amounts'));
    await t.pumpAndSettle();
    expect(find.text(book.goalStatus), findsNothing);
    expect(find.text('Trends'), findsNothing);
    expect(find.text('₹ ••••••'), findsNWidgets(3));
    await t.tap(find.byTooltip('Show card amounts'));
    await t.pumpAndSettle();
    expect(find.text('Trends'), findsOneWidget);
  });
  testWidgets('Scrub a flat series across the year boundary', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: FlowExplorer([
              (month: '2026-01', incoming: 0, outgoing: 0, net: 0),
              (month: '2025-12', incoming: 0, outgoing: 0, net: 0),
            ], ProfileType.personal),
          ),
        ),
      ),
    );
    final chart = find.byWidgetPredicate(
      (w) =>
          w is GestureDetector &&
          w.onHorizontalDragUpdate != null &&
          w.onTapUp != null,
    );
    await t.drag(chart, const Offset(-220, 0));
    await t.pumpAndSettle();
    expect(find.text('Dec 2025'), findsOneWidget);
    expect(find.text('First month shown'), findsOneWidget);
  });
}
