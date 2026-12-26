import 'package:finsight/features/personal/data/personal_dashboard_data.dart';
import 'package:finsight/features/personal/plan/purchase.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/finsight_test_utils.dart';

void main() {
  test('positive rupee amounts preserve paise', () {
    expect(parsePaise(' 123.4 '), 12340);
    expect(parsePaise('0.01'), 1);
    for (final input in ['', '0', '-1', 'NaN', '1e3', '1.003', '12345678901']) {
      expect(parsePaise(input), isNull);
    }
  });
  test('checks limits in order without changing the dashboard', () {
    final data = PersonalDashboardData.demo();
    expect(PurchaseImpact(data, 980000).assessment, 'At your limit');
    expect(
      PurchaseImpact(data, 980001).assessment,
      'Above safe-to-spend amount',
    );
    expect(PurchaseImpact(data, 1155001).assessment, 'Over monthly budget');
    expect(PurchaseImpact(data, 18425001).assessment, 'Insufficient balance');
    expect(data.budget.remaining, 11550);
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
