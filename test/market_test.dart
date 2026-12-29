import 'package:finsight/features/planner/register.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/features/planner/market.dart';
import 'package:finsight/finance/domain/tools.dart';
import 'package:finsight/finance/state/planner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Gold never offers a receipt action for a claim', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bookProvider(ProfileType.personal).overrideWith(
            (ref) async => (
              gold: (
                mg: 1,
                price: 1000000,
                value: 1000,
                cost: 1000,
                realised: 0,
                updated: null,
              ),
              worth: <({String day, int cash, int assets, int debts})>[],
              items: [
                const PlanItem(
                  'abc',
                  'claim',
                  'Outpatient tests',
                  null,
                  100,
                  0,
                  0,
                  0,
                  0,
                  false,
                  0,
                ),
              ],
              activity: [
                (kind: 'buy', label: 'Gold purchase'),
                (kind: 'claim', label: 'Medical'),
              ],
            ),
          ),
          marketProvider.overrideWith((ref) => Stream<GoldQuote?>.value(null)),
        ],
        child: const MaterialApp(
          home: Scaffold(body: RegisterLink(ProfileType.personal)),
        ),
      ),
    );
    await tester.tap(find.text('Virtual gold'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Gold history'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Gold history'));
    await tester.pumpAndSettle();
    expect(find.text('Gold purchase'), findsOneWidget);
    expect(find.text('Medical'), findsNothing);
    expect(find.text('Outpatient tests'), findsNothing);
    expect(find.text('Record receipt'), findsNothing);
  });

  test('Milligrams and purity round once at the paise boundary', () {
    expect(goldValue(1000000, 1000), 1000000);
    expect(goldValue(1000000, 1000, karat: 22), 916667);
    expect(goldValue(1000000, 1, karat: 18), 750);
    expect(goldValue(500, 1), 1);
    expect(() => goldValue(100, -1), throwsArgumentError);
    expect(() => goldValue(100, 1, karat: 25), throwsArgumentError);
  });
  for (final state in ['recent', 'stale', 'offline']) {
    testWidgets('Quote controls · $state', (tester) async {
      int? chosen;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            marketProvider.overrideWith(
              (_) => Stream<GoldQuote?>.value(
                state == 'offline'
                    ? null
                    : (
                        price: 1000000,
                        asOf: DateTime.utc(2026),
                        stale: state == 'stale',
                      ),
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: GoldMarket((
                  mg: 500,
                  price: 800000,
                  value: 400000,
                  cost: 400000,
                  realised: 0,
                  updated: null,
                ), (v) => chosen = v),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.text('Review 24K price for portfolio');
      expect(chosen, isNull);
      if (state == 'recent') {
        await tester.tap(find.text('22K'));
        await tester.enterText(find.byType(TextFormField), '1.0001');
        await tester.pumpAndSettle();
        expect(find.textContaining('up to 3 decimals'), findsOneWidget);
        await tester.ensureVisible(button);
        await tester.tap(button);
        expect(chosen, 1000000);
      } else {
        expect(button, findsNothing);
        expect(
          find.textContaining(state == 'stale' ? 'Delayed' : 'unavailable'),
          findsOneWidget,
        );
      }
    });
  }
}
