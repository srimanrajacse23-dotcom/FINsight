import 'money.dart';
import 'planning.dart';

MonetaryAmount goalPace(SavingsGoal goal, DateTime today) {
  final due = goal.deadline;
  final count = (due.year - today.year) * 12 + due.month - today.month + 1;
  return MonetaryAmount(
    count <= 1
        ? goal.remaining.minor
        : (goal.remaining.minor + count - 1) ~/ count,
  );
}

int positiveUnits(String input) {
  final n = int.tryParse(input, radix: 10);
  if (n == null || n < 1 || n > 1000000) {
    throw ArgumentError('Use a whole number between 1 and 1,000,000.');
  }
  return n;
}

int milligrams(String input) {
  final m = RegExp(r'^(\d{1,4})(?:\.(\d{1,3}))?$').firstMatch(input);
  if (m == null) {
    throw ArgumentError('Enter grams with up to three decimal places.');
  }
  return positiveUnits('${m[1]}${(m[2] ?? '').padRight(3, '0')}');
}

String grams(int mg) =>
    '${mg ~/ 1000}.${(mg % 1000).toString().padLeft(3, "0")} g';

typedef Instalment = ({int interest, int payment, int remaining});

int monthlyInterest(int debt, int annualBasisPoints) =>
    ((BigInt.from(debt) * BigInt.from(annualBasisPoints) +
                BigInt.from(60000)) ~/
            BigInt.from(120000))
        .toInt();

/// Find the smallest fixed payment that amortises the balance. Monthly
/// interest is rounded half up to a paise. The final payment may be smaller.
List<Instalment> amortise(
  int principal,
  int annualBasisPoints,
  int months, {
  int extra = 0,
}) {
  if (principal < 1 ||
      principal > 999999999999 ||
      annualBasisPoints < 0 ||
      annualBasisPoints > 10000 ||
      months < 1 ||
      months > 480 ||
      extra < 0 ||
      extra > 999999999999) {
    throw ArgumentError('Check amount, rate (0–100%) and term (1–480 months).');
  }
  int interest(int debt) => monthlyInterest(debt, annualBasisPoints);
  var low = interest(principal) + 1, high = principal + interest(principal);
  while (low < high) {
    final mid = (high + low) ~/ 2;
    var debt = principal;
    for (var i = 0; i < months && debt > 0; i++) {
      debt += interest(debt) - mid;
    }
    if (debt > 0) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  var debt = principal;
  final result = <Instalment>[];
  while (debt > 0) {
    final charge = interest(debt);
    final payment = (low + extra).clamp(0, debt + charge);
    debt += charge - payment;
    result.add((payment: payment, interest: charge, remaining: debt));
  }
  return result;
}

class PlanItem {
  const PlanItem(
    this.id,
    this.kind,
    this.name,
    this.due,
    this.amount,
    this.paid,
    this.expenses,
    this.units,
    this.hours,
    this.closed,
    this.cost,
  );
  final String id, kind, name;
  final String? due;
  final int amount, paid, expenses, units, hours, cost;
  final bool closed;
}

typedef Holding = ({
  int mg,
  int price,
  int value,
  int cost,
  int realised,
  DateTime? updated,
});
typedef PlanBook = ({
  Holding gold,
  List<({String day, int cash, int assets, int debts})> worth,
  List<PlanItem> items,
  List<({String kind, String label})> activity,
});
typedef CalendarEntry = ({
  String id,
  String name,
  DateTime due,
  int amount,
  String frequency,
  bool paused,
});

typedef GoldQuote = ({int price, DateTime asOf, bool stale});

int averageGoldCost(int cost, int mg) {
  if (cost < 0 || mg <= 0) throw ArgumentError('Invalid holding');
  final gram =
      (BigInt.from(cost) * BigInt.from(1000) + BigInt.from(mg ~/ 2)) ~/
      BigInt.from(mg);
  if (gram > BigInt.from(9007199254740991)) throw RangeError('Unsafe cost');
  return gram.toInt();
}

int goldValue(int price, int mg, {int karat = 24}) {
  if (price <= 0 || mg < 0 || karat < 1 || karat > 24) {
    throw ArgumentError('Invalid gold input');
  }
  final paise =
      (BigInt.from(price) * BigInt.from(mg) * BigInt.from(karat) +
          BigInt.from(12000)) ~/
      BigInt.from(24000);
  if (paise > BigInt.from(9007199254740991)) {
    throw RangeError('Unsafe valuation');
  }
  return paise.toInt();
}
