import 'money.dart';

int retailTotal(int subtotal, int discount, int basisPoints) {
  if (discount < 0 ||
      discount >= subtotal ||
      basisPoints < 0 ||
      basisPoints > 10000 ||
      subtotal > 999999999999) {
    throw ArgumentError('Check discount, tax and subtotal');
  }
  final base = subtotal - discount;
  return base +
      ((BigInt.from(base) * BigInt.from(basisPoints) + BigInt.from(5000)) ~/
              BigInt.from(10000))
          .toInt();
}

int hourlyPrice(int minutes, int rate) =>
    ((BigInt.from(minutes) * BigInt.from(rate) + BigInt.from(30)) ~/
            BigInt.from(60))
        .toInt();
int zeroAmount(String text) {
  if (RegExp(r'^0+(?:\.0{1,2})?$').hasMatch(text)) return 0;
  return parseAmount(text)?.minor ??
      (throw ArgumentError('Enter an INR amount with up to two decimals'));
}

int whole(String text, {bool zero = false}) {
  final value = RegExp(r"^[0-9]+$").hasMatch(text) ? int.tryParse(text) : null;
  if (value == null || value < (zero ? 0 : 1) || value > 1000000) {
    throw ArgumentError('Check quantity or duration');
  }
  return value;
}

class StudioRow {
  StudioRow(this.data);
  final Map<String, dynamic> data;
  String text(String key) => data[key]?.toString() ?? '';
  String get name => text('name');
  String get productLabel => [
    name,
    text('sku'),
    text('variant'),
  ].where((v) => v.isNotEmpty).join(' · ');
  String get id => text('id');
  String get kind => text('kind');
  int n(String key) => (data[key] as int?) ?? 0;
  bool yes(String key) => data[key] == true;
  List<StudioRow> rows(String key) => [
    for (final v in data[key] ?? []) StudioRow(v),
  ];
  int get due => yes('returned') ? 0 : n('amount') - n('paid');
}

extension StudioSum on Iterable<StudioRow> {
  int sum(String key) => fold(0, (v, r) => v + r.n(key));
}

class StudioBook extends StudioRow {
  StudioBook(super.data);
  List<StudioRow> all(String key) => [
    for (final v in data[key].values) StudioRow(v),
  ];
  StudioRow? find(String key, String id) =>
      data[key][id] == null ? null : StudioRow(data[key][id]);
  List<StudioRow> get history => rows('history').reversed.toList();
  List<StudioRow> get invoices => all('docs').reversed.toList();
  String get today => text('today');
  List<int> get months => List<int>.from(data['months']);
  int get forecast => months.skip(1).take(3).reduce((a, b) => a + b) ~/ 3;
  int get dueTotal => invoices.fold(0, (v, d) => v + d.due);
  int get unbilledMinutes => all('items').sum('unbilled');
  int get workMinutes => all('times').sum('minutes');
}
