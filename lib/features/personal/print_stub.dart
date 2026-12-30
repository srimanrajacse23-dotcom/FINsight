import '../../finance/domain/statement.dart';
import '../../finance/domain/work.dart';
import '../../app/android_tools.dart';

void printStatement(String title, String summary, List<StatementRow> rows) =>
    printDocument(title, [
      summary,
      '',
      for (final r in rows)
        [
          r.day,
          r.kind,
          r.category,
          r.merchant,
          workMoney(r.amount),
        ].join(' · '),
    ]);
