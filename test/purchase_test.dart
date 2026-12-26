import 'package:finsight/finance/data/demo_repository.dart';
import 'package:finsight/finance/domain/money.dart';
import 'package:finsight/finance/domain/purchase.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/finsight_test_utils.dart';

void main() {
  test('positive rupee amounts preserve paise', () {
    expect(parseAmount(' 123.4 ')?.minor, 12340);
    expect(parseAmount('0.01')?.minor, 1);
    for (final input in ['', '0', '-1', 'NaN', '1e3', '1.003', '12345678901']) {
      expect(parseAmount(input), isNull);
    }
  });
  test('checks limits in order without changing the dashboard', () async {
    final data = await DemoRepository(DateTime.now()).snapshot();
    expect(
      PurchaseImpact(data, MonetaryAmount(980000)).assessment,
      'At your limit',
    );
    expect(
      PurchaseImpact(data, MonetaryAmount(980001)).assessment,
      'Above safe-to-spend amount',
    );
    expect(
      PurchaseImpact(data, MonetaryAmount(1155001)).assessment,
      'Over monthly budget',
    );
    expect(
      PurchaseImpact(data, MonetaryAmount(18425001)).assessment,
      'Insufficient balance',
    );
    expect(data.budget.remaining.minor, 1155000);
  });
  testWidgets(
    'Plan previews a purchase and clears stale results on invalid input',
    (tester) async {
      await pumpFinSight(tester, initialLocation: '/dashboard/personal/plan');
      final field = find.byType(TextField);
      await tester.enterText(field, '12000.25');
      await tester.pumpAndSettle();
      expect(find.text('₹1,72,249.75'), findsOneWidget);
      expect(find.text('₹450.25 short'), findsOneWidget);
      expect(find.text('₹2,200.25 short'), findsOneWidget);
      await tester.enterText(field, '-2');
      await tester.pumpAndSettle();
      expect(find.text('Before purchase'), findsOneWidget);
      expect(find.textContaining('Enter a positive'), findsOneWidget);
    },
  );
}
