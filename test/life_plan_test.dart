import 'dart:convert';

import 'package:finsight/auth/api_client.dart';
import 'package:finsight/auth/session.dart';
import 'package:finsight/features/personal/life_plan.dart';
import 'package:finsight/finance/data/demo_repository.dart';
import 'package:finsight/finance/domain/life_plan.dart';
import 'package:finsight/finance/domain/money.dart';
import 'package:finsight/finance/domain/planning.dart';
import 'package:finsight/finance/domain/tools.dart';
import 'package:finsight/finance/state/finance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Ledger extends DemoRepository {
  _Ledger() : super(DateTime.now());
  @override
  bool get isDemo => false;
}

DebtPlan debt(String name, int principal, int payment, int rate) => DebtPlan(
  id: name,
  name: name,
  outstanding: principal,
  payment: payment,
  rate: rate,
  interest: 0,
  count: 0,
  next: null,
  stopped: false,
);

void main() {
  test(
    'repayment comparison reallocates spare cash with monthly paise rounding',
    () {
      expect(monthlyInterest(250, 1200), 3);
      expect(monthlyInterest(999999999999, 10000), 83333333333);
      final study = debt('Study', 250, 100, 1200);
      expect(comparePayoff([study], 0, Priority.snowball), (
        months: 3,
        interest: 6,
        first: 'Study',
      ));
      final debts = [study, debt('Card', 800, 80, 2400)];
      final high = comparePayoff(debts, 80, Priority.avalanche);
      final small = comparePayoff(debts, 80, Priority.snowball);
      expect(high.first, 'Card');
      expect(small.first, 'Study');
      expect(high.interest, lessThan(small.interest));
      expect(
        high.months,
        lessThan(comparePayoff(debts, 0, Priority.avalanche).months),
      );
      expect(study.outstanding, 250);
    },
  );

  test('reserve and APR limits stay exact', () {
    expect(parseApr('0.01'), 1);
    expect(parseApr('100.00'), 10000);
    for (final value in ['100.01', '1.333', '1e2', '-2']) {
      expect(() => parseApr(value), throwsArgumentError);
    }
    expect(emergencyTarget(MonetaryAmount(1051), 3).minor, 3153);
    expect(
      () => emergencyTarget(MonetaryAmount(999999999999), 12),
      throwsArgumentError,
    );
    expect(() => emergencyTarget(MonetaryAmount(100), 0), throwsArgumentError);
  });

  test('annualised cost excludes paused plans and reopened predecessors', () {
    Obligation item(Frequency f, {bool paused = false, bool annual = true}) => (
      id: '1',
      name: 'Bill',
      amount: 101,
      frequency: f,
      due: DateTime(2026),
      paused: paused,
      annual: annual,
      pending: null,
    );
    expect(
      annualCost([
        item(Frequency.weekly),
        item(Frequency.monthly),
        item(Frequency.quarterly),
        item(Frequency.yearly),
        item(Frequency.weekly, paused: true),
        item(Frequency.monthly, annual: false),
      ]),
      101 * (52 + 12 + 4 + 1),
    );
  });

  testWidgets(
    'phone requires review, posts paise once and shares reserve with goals',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final ledger = _Ledger();
      final writes = <Json>[];
      final api = ApiClient(
        'https://example.test',
        client: MockClient((req) async {
          if (req.url.path.endsWith('/login')) {
            return http.Response(
              jsonEncode({
                'user': {'id': 'sample'},
                'access': 'fixture',
                'refresh': 'fixture',
              }),
              200,
            );
          }
          if (req.method == 'POST') {
            writes.add(jsonDecode(req.body));
            return http.Response('{}', 200);
          }
          expect(req.url.path, endsWith('personal-plan'));
          return http.Response(
            jsonEncode({
              'debts': [],
              'renewals': [],
              'suggestions': [
                {
                  'name': 'Cinema',
                  'evidence': 'v1',
                  'amount': 49900,
                  'frequency': 'monthly',
                  'due': '2027-02-01',
                  'history': ['2026-11-01', '2026-12-01', '2027-01-01'],
                },
              ],
            }),
            200,
          );
        }),
      );
      addTearDown(api.close);
      await api.login('example@example.test', 'dummy');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            financeRepositoryProvider.overrideWithValue(ledger),
            apiProvider.overrideWithValue(api),
          ],
          child: const MaterialApp(home: LifePlanScreen()),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> press(String label) async {
        final button = find.text(label);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      Future<void> input(String label, String text) =>
          tester.enterText(find.byKey(ValueKey(label)), text);
      await press('Add debt');
      await input('Debt name', 'Study');
      await input('Outstanding principal', '123.45');
      await input('Annual interest (%)', '1.25');
      await input('Monthly payment', '25');
      expect(writes, isEmpty);
      await press('Schedule bills');
      expect(writes.single['principal'], 12345);
      expect(writes.single['rate'], 125);
      await press('Subscriptions');
      await press('Review Cinema');
      await press('Back');
      expect(writes, hasLength(1));
      await press('Review Cinema');
      await press('Track subscription');
      expect(writes.last['amount'], 49900);
      expect(writes.last['evidence'], 'v1');
      await press('Reserve');
      await tester.enterText(find.byType(TextField), '200.50');
      await tester.pumpAndSettle();
      expect(find.text('Target · ₹601.50'), findsOneWidget);
      await press('Create emergency fund');
      await press('Save');
      expect((await ledger.snapshot()).plan.goals.first.target.minor, 60150);
      await press('Set aside money');
      await input('Contribution', '100');
      await press('Save');
      expect((await ledger.snapshot()).plan.earmarked.minor, 10000);
      expect(tester.takeException(), isNull);
    },
  );
}
