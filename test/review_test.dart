import 'package:finsight/app/privacy.dart';
import 'package:finsight/finance/domain/centre.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Forecast estimates only use earlier closed months', () {
    final flows = [
      for (final n in [900, 300, 300, 300])
        (month: 'period', incoming: n, outgoing: 50, net: n - 50),
    ];
    expect(rollingChecks(flows).single.estimate, 250);
    expect(rollingChecks(flows).single.actual, 850);
    expect(consistency(flows.skip(1).toList()), 100);
    expect(rollingChecks(flows.skip(1).toList()), isEmpty);
  });

  test(
    'Daily aggregation includes credits and compares signed net changes',
    () {
      final review = Review(
        {
          '2026-12-01': (incoming: 125, outgoing: 90, count: 2),
          '2026-12-02': (incoming: 0, outgoing: -10, count: 1),
        },
        {},
        {},
        '2026-11-29',
        120,
        160,
        [],
        [],
      );
      expect(review.net, 45);
      expect(review.change, 85);
      expect(review.weekdays[DateTime(2026, 12, 1).weekday], 125);
    },
  );
  test(
    'Board layout remembers one copy of each visited tool and isolates drafts',
    () {
      final board = BoardLayout()
        ..visit('alerts')
        ..visit('reports')
        ..visit('alerts')
        ..move(0, 4);
      expect(board.recent, ['alerts', 'reports']);
      expect(board.sections[4], 'Cash flow');
      board.drafts['amount'] = '15';
      expect(BoardLayout().drafts, isEmpty);
    },
  );
  testWidgets('Idle cover waits for the session PIN', (t) async {
    final key = GlobalKey<PrivacyCoverState>();
    await t.pumpWidget(
      MaterialApp(
        home: PrivacyCover(key: key, child: const Text('Private')),
      ),
    );
    key.currentState!
      ..configure('123456')
      ..preferences(inactivity: true);
    await t.pump(const Duration(minutes: 5));
    await t.pump();
    expect(find.text('Private'), findsNothing);
    await t.enterText(find.byType(TextField), '111111');
    await t.tap(find.text('Reveal screen'));
    await t.pump();
    expect(find.text('Private'), findsNothing);
    await t.enterText(find.byType(TextField), '123456');
    await t.tap(find.text('Reveal screen'));
    await t.pump();
    expect(find.text('Private'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
