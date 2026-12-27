import 'package:finsight/finance/domain/freelance.dart';
import 'package:finsight/finance/domain/studio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Timesheets split by calendar month and Monday independently', () {
    final rows = [
      for (final d in ['2026-12-31', '2027-01-03', '2027-01-04'])
        StudioRow({'day': d, 'minutes': 35}),
    ];
    final weekly = freelanceSheets(rows, weekly: true);
    final monthly = freelanceSheets(rows, weekly: false);
    expect(weekly['2026-12-28']!.sum('minutes'), 70);
    expect(weekly['2027-01-04']!.sum('minutes'), 35);
    expect(monthly['2027-01']!.sum('minutes'), 70);
  });
  test('Hourly figures and reserves preserve paise and cap quotes', () {
    expect(realizedHourlyRate(1000, 90), 666);
    expect(realizedHourlyRate(1000, 0), isNull);
    final p = freelancePlan(
      minutes: 90,
      hourly: 1001,
      costs: 501,
      percent: 10,
      essential: 2000,
      months: 3,
    );
    expect(p, (quote: 2003, tax: 151, reserve: 6000));
    expect(
      () => freelancePlan(
        minutes: 61,
        hourly: 999999999999,
        costs: 1,
        percent: 10,
        essential: 0,
        months: 6,
      ),
      throwsArgumentError,
    );
  });
  test(
    'Client shares aggregate across projects and exclude unassigned receipts',
    () {
      final b = StudioBook({
        'people': {
          'a': {'id': 'a'},
          'b': {'id': 'b'},
        },
        'items': {
          '1': {'paid': 900},
          '2': {'party': 'a', 'paid': 10},
          '3': {'party': 'a', 'paid': 20},
          '4': {'party': 'b', 'paid': 60},
        },
      });
      expect(clientMix(b).map((e) => e.percentage), [67, 33]);
      expect(clientMix(b).first.client.id, 'b');
    },
  );
}
