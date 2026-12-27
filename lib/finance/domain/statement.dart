import 'dart:convert';

import 'money.dart';

typedef StatementRow = ({
  String day,
  String kind,
  String category,
  String merchant,
  int amount,
});
typedef ImportLine = ({StatementRow row, String reference, String description});

String exportCsv(List<StatementRow> rows) {
  String quote(String text) {
    final safe = RegExp(r'^\s*[=+@-]').hasMatch(text) ? "'$text" : text;
    return '"${safe.replaceAll('"', '""')}"';
  }

  return [
    'Date,Type,Category,Merchant,Amount INR',
    for (final r in rows)
      [
        r.day,
        r.kind,
        r.category,
        r.merchant,
        '${r.amount ~/ 100}.${(r.amount % 100).toString().padLeft(2, "0")}',
      ].map(quote).join(','),
  ].join('\r\n');
}

const statementHeader =
    'reference,date,type,amount,description,category,merchant';
List<ImportLine> readStatement(String source, DateTime now) {
  final lines = const LineSplitter().convert(source.trim());
  if (lines.isEmpty ||
      lines.first.toLowerCase() != statementHeader ||
      lines.length < 2 ||
      lines.length > 101) {
    throw const FormatException('Use the exact header and 1–100 rows.');
  }
  final seen = <String>{};
  final result = <ImportLine>[];
  final today = now
      .toUtc()
      .add(const Duration(hours: 5, minutes: 30))
      .toIso8601String()
      .substring(0, 10);
  final cell = RegExp(r'(?:"((?:[^"]|"")*)"|([^",]*))(?:,|$)');
  for (var i = 1; i < lines.length; i++) {
    final line = lines[i];
    final fields = <String>[];
    var pos = 0;
    while (pos < line.length) {
      final match = cell.matchAsPrefix(line, pos);
      if (match == null || match.end == pos) {
        throw FormatException('Invalid CSV on line ${i + 1}.');
      }
      fields.add((match[1]?.replaceAll('""', '"') ?? match[2]!).trim());
      pos = match.end;
    }
    if (line.endsWith(',')) fields.add('');
    if (fields.length != 7) {
      throw FormatException('Expected seven fields on line ${i + 1}.');
    }
    final [key, day, kind, amount, description, category, merchant] = fields;
    final parsed = DateTime.tryParse(day);
    final value = parseAmount(amount);
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,42}$').hasMatch(key) || !seen.add(key)) {
      throw FormatException('Check unique reference on line ${i + 1}.');
    }
    if (parsed == null ||
        parsed.year < 1900 ||
        parsed.toIso8601String().split('T').first != day ||
        day.compareTo(today) > 0 ||
        value == null ||
        !['income', 'expense'].contains(kind) ||
        description.isEmpty ||
        description.length > 100 ||
        category.isEmpty ||
        category.length > 80 ||
        merchant.length > 80) {
      throw FormatException(
        'Check date, type, INR amount and labels on line ${i + 1}.',
      );
    }
    result.add((
      reference: key,
      description: description,
      row: (
        day: day,
        kind: kind,
        amount: value.minor,
        category: category,
        merchant: merchant,
      ),
    ));
  }
  return result;
}
