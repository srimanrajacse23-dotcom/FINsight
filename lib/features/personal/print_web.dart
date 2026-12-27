import 'package:web/web.dart' as web;

import '../../finance/domain/statement.dart';
import '../../finance/domain/work.dart';

void printStatement(String title, String summary, List<StatementRow> rows) {
  final win = web.window.open('about:blank', '_blank');
  if (win == null) throw StateError('Allow a print window and try again.');
  final doc = win.document;
  doc.title = 'FINsight · Personal report';
  final css = doc.createElement('style')
    ..textContent =
        'body{font:14px system-ui;color:#143931;margin:6%} table{border-collapse:collapse;width:100%;table-layout:fixed}td,th{padding:8px;text-align:left;border-bottom:1px solid #ddd;overflow-wrap:anywhere}tr{break-inside:avoid}th:last-child,td:last-child{text-align:right}';
  doc.head!.appendChild(css);
  void add(String tag, String text) =>
      doc.body!.appendChild(doc.createElement(tag)..textContent = text);
  add('h1', 'FINsight · Personal');
  add('h2', title);
  add('p', summary);
  add(
    'p',
    'Generated ${DateTime.now().toLocal().toString().substring(0, 16)} · Refunds offset expenses. Transfers excluded.',
  );
  final table = doc.createElement('table');
  doc.body!.appendChild(table);
  void row(List<String> cells, bool header) {
    final tr = doc.createElement('tr');
    for (final cell in cells) {
      tr.appendChild(
        doc.createElement(header ? 'th' : 'td')..textContent = cell,
      );
    }
    table.appendChild(tr);
  }

  row(['Date', 'Type', 'Category', 'Merchant', 'Amount'], true);
  for (final r in rows) {
    row([r.day, r.kind, r.category, r.merchant, workMoney(r.amount)], false);
  }
  win.print();
}
