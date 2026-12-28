import 'package:finsight/finance/domain/business.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  BusinessBooks example({int direct = 300}) => BusinessBooks(
    today: '2026-03-02',
    owner: 'Fixture',
    parties: [],
    documents: [],
    journal: [],
    errors: [],
    matched: 0,
    trial: [
      for (final entry in {
        'Bank': 500,
        'Cash': 50,
        'Revenue': -1000,
        'Direct costs': direct,
        'Overheads': 101,
      }.entries)
        (
          account: entry.key,
          balance: entry.value,
          debit: entry.key == 'Bank' ? 700 : 50,
          credit: 0,
        ),
    ],
    months: [
      for (final m in [5000, 1, 2, 3])
        (month: 'month', revenue: m, expenses: m * 2),
    ],
  );
  test('Accrual margin, cash and break-even round up separately', () {
    final b = example();
    expect(b.funds, 550);
    expect(b.receipts, 750);
    expect(b.net, 599);
    expect(b.breakEven, 145);
    expect(example(direct: 1000).breakEven, isNull);
  });
  test('Forecast excludes open month', () {
    expect(example().forecastRevenue, 2);
    expect(example().forecastExpenses, 4);
  });
  test('Only open issued documents overdue before local today', () {
    Document item(String due, {int left = 1, String? issued = '2026-01-01'}) =>
        (
          id: 'a',
          party: null,
          number: 'INV',
          name: 'Work',
          due: due,
          issued: issued,
          kind: 'invoice',
          amount: 10,
          paid: 10 - left,
          remaining: left,
          breakdown: <String>[],
          credited: 0,
          history: <History>[],
        );
    final b = example();
    expect(b.overdue(item('2026-03-01')), isTrue);
    expect(b.overdue(item('2026-03-02')), isFalse);
    expect(b.overdue(item('2026-03-01', left: 0)), isFalse);
    expect(b.overdue(item('2026-03-01', issued: null)), isFalse);
  });
}
