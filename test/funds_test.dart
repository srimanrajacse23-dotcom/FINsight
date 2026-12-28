import 'package:finsight/features/dashboard/funds.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/domain/funds.dart';
import 'package:finsight/finance/state/funds.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const sample = Funds(
  '2026-01-01',
  {'Main': 500, 'Bank': 100},
  [
    (
      key: 'sample',
      day: '2026-01-01',
      amount: -100,
      label: 'Cafe',
      account: 'Bank',
      reference: 'one',
      category: 'Food',
    ),
  ],
  [(category: 'Food', spent: 100, limit: 80)],
  {},
  [],
);
void main() {
  test('Match respects dates, direction, account and reference', () {
    const Draft d = (
      label: 'Coffee',
      day: '2026-01-01',
      amount: 100,
      category: 'Food',
      reference: 'one',
      kind: 'expense',
    );
    expect(sample.possible('Bank', d).single.key, 'sample');
    expect(sample.possible('Main', d), isEmpty);
    expect(sample.used('Bank', d), isTrue);
    expect(sample.used('Main', d), isFalse);
    expect(
      sample.possible('Bank', (
        label: 'Coffee',
        day: d.day,
        amount: 100,
        category: d.category,
        reference: d.reference,
        kind: 'income',
      )),
      isEmpty,
    );
  });
  for (final p in ProfileType.values.skip(1)) {
    testWidgets('Account review on a narrow screen for ${p.name}', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 840));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            fundsProvider.overrideWith((ref, profile) async {
              expect(profile, p);
              return sample;
            }),
          ],
          child: MaterialApp(home: FundsScreen(p)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Bank ·'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expense'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.enterText(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextFormField),
            )
            .at(1),
        '1',
      );
      await tester.pump();
      expect(find.textContaining('Possible duplicates'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Post entry'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
