import 'package:flutter_test/flutter_test.dart';
import 'package:finsight/finance/domain/scenarios.dart';
import 'package:finsight/finance/domain/work.dart';

void main() {
  MonthFlow row(int i) => (
    month: 'm',
    incoming: i,
    outgoing: i == 0 ? 0 : 100,
    net: i == 0 ? 0 : i - 100,
  );
  Scenario? predict(List<int> rows) => Scenario.from(rows.map(row).toList());
  test('Needs three consecutive active completed months', () {
    expect(predict([1, 20, 30]), isNull);
    expect(predict([1, 20, 0, 40]), isNull);
    final s = predict([0, 200, 300, 400])!;
    expect(s.errors, isEmpty);
    expect(s.net(-20, 20), 120);
  });
  test('Rolling test excludes current activity and resists one outlier', () {
    for (final current in [0, 900000]) {
      final s = predict([current, 200, 200, 5000, 200, 200])!;
      expect(s.count, 2);
      expect(s.method, Estimate.median);
      expect(s.errors[Estimate.median], 0);
      expect(s.net(0, 0), 100);
    }
  });
}
