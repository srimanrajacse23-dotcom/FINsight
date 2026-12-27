import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:finsight/finance/domain/money.dart';
import 'package:finsight/finance/domain/planning.dart';
import 'package:finsight/finance/domain/tools.dart';
import 'package:finsight/finance/domain/statement.dart';
import 'package:finsight/features/planner/loan.dart';
import 'package:finsight/app/privacy.dart';

void main() {
  testWidgets('Cover hides private semantics until explicit reveal', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PrivacyCover(child: Scaffold(body: Text('Private balance'))),
      ),
    );
    final cover = tester.state<PrivacyCoverState>(find.byType(PrivacyCover));
    expect(find.bySemanticsLabel('Private balance'), findsOneWidget);
    cover.preferences(auto: true, reduce: true);
    await tester.pump();
    expect(
      MediaQuery.disableAnimationsOf(tester.element(find.byType(Scaffold))),
      isTrue,
    );
    cover.didChangeAppLifecycleState(AppLifecycleState.hidden);
    cover.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Private balance'), findsNothing);
    expect(find.text('Private balance'), findsNothing);
    await tester.tap(find.text('Reveal screen'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Private balance'), findsOneWidget);
  });

  test('Fixed instalments settle every paise including the final rounding adjustment', () {
    for (final rate in [0, 1, 725, 1200, 10000]) {
      for (final term in [1, 12, 240, 480]) {
        final base = amortise(12345678, rate, term);
        final early = amortise(12345678, rate, term, extra: 100000);
        for (final rows in [base, early]) {
          expect(rows.last.remaining, 0);
          expect(rows.length, lessThanOrEqualTo(term));
          expect(
            rows.fold<int>(0, (n, r) => n + r.payment - r.interest),
            12345678,
          );
        }
        expect(early.length, lessThanOrEqualTo(base.length));
      }
    }
    expect(amortise(100, 0, 3).last.payment, 32);
    expect(() => amortise(100, -1, 3), throwsArgumentError);
  });
  test('Partial grams, invalid precision and saving across year boundary', () {
    expect(grams(milligrams('3.05')), '3.050 g');
    for (final invalid in ['0', '1.0001', '-0.2', '1001', '1e7']) {
      expect(() => milligrams(invalid), throwsArgumentError);
    }
    final goal = SavingsGoal(
      'id',
      'Travel',
      MonetaryAmount(10001),
      DateTime(2027, 1),
    );
    expect(goalPace(goal, DateTime(2026, 12)).minor, 5001);
    expect(goalPace(goal, DateTime(2027, 3)).minor, 10001);
  });
  test('CSV checks precision, quoted commas, duplicate references and calendar days', () {
    const line =
        'ref_01,2026-01-01,expense,100.21,"Lunch, team",Dining,"Cafe ""A"""';
    final now = DateTime.utc(2026, 1, 1);
    List<ImportLine> read(String row) =>
        readStatement('$statementHeader\n$row', now);
    final parsed = read(line).single;
    expect(parsed.row.merchant, 'Cafe "A"');
    expect(parsed.row.amount, 10021);
    expect(parsed.description, 'Lunch, team');
    expect(read('x,2026-01-01,income,10,Gift,Other,').single.row.merchant, '');
    for (final bad in [
      '$line\n$line',
      line.replaceFirst('100.21', '100.211'),
      line.replaceFirst('01-01', '02-30'),
      line.replaceFirst('2026', '2027'),
      line.replaceFirst('expense', 'transfer'),
    ]) {
      expect(() => read(bad), throwsFormatException);
    }
    final csv = exportCsv([read(line.replaceFirst('Cafe', '=Cafe')).first.row]);
    expect(csv, contains("'=Cafe"));
    expect(csv, contains('100.21'));
  });
  testWidgets(
    'Loan preview fits narrow screens and updates after extra payments',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: LoanPlanner()));
      final fields = find.byType(TextField);
      for (final (i, text) in ['1200', '0', '12'].indexed) {
        await tester.enterText(fields.at(i), text);
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('12 payments'), findsOneWidget);
      await tester.enterText(fields.last, '100');
      await tester.pumpAndSettle();
      expect(find.textContaining('6 payments'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
