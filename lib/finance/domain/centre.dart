import 'profile.dart';
import 'work.dart';

typedef Notice = ({
  String id,
  String day,
  String kind,
  String title,
  String detail,
  int? amount,
  bool read,
});
typedef Answer = ({String question, String answer, List<String> evidence});
typedef ProfileReport = ({
  ProfileType profile,
  List<MonthFlow> months,
  int? forecastIncome,
  int? forecastExpenses,
});
typedef CentreOverview = ({
  String today,
  List<Notice> calendar,
  List<Notice> alerts,
  List<Answer> coach,
  ProfileReport report,
});
typedef Lookup = ({ProfileType profile, String term, int page, bool audit});
typedef Matches = ({List<Notice> items, bool more});
typedef VaultItem = ({String id, String title, String day});

typedef ReviewQuery = ({ProfileType profile, String start, String end});
typedef Daily = ({int incoming, int outgoing, int count});

class Review {
  Review(
    this.days,
    this.groups,
    this.hours,
    this.previous,
    this.priorIn,
    this.priorOut,
    this.facts,
    this.repeats, {
    this.departments = const {},
    this.gap,
  });
  final Map<String, int> departments;
  final int? gap;
  final Map<String, Daily> days;
  final Map<String, int> groups, hours;
  final String previous;
  final int priorIn, priorOut;
  final List<String> facts, repeats;
  late final incoming = days.values.fold<int>(0, (a, b) => a + b.incoming);
  late final outgoing = days.values.fold<int>(0, (a, b) => a + b.outgoing);
  int get net => incoming - outgoing;
  int get change => net - priorIn + priorOut;
  late final weekdays = <int, int>{
    for (var i = 1; i <= 7; i++)
      i: days.entries
          .where((e) => DateTime.parse(e.key).weekday == i)
          .fold<int>(0, (a, e) => a + e.value.incoming),
  };
}

class BoardLayout {
  final sections = [
    'Cash flow',
    'Spotlight',
    'Calendar',
    'Spending',
    'Activity',
    'What if?',
    'Coach',
    'Evaluation',
  ];
  final collapsed = <String>{};
  final pinned = <String>{};
  final recent = <String>[];
  final drafts = <String, String>{};
  void move(int i, int j) {
    final name = sections.removeAt(i);
    sections.insert(j, name);
  }

  void visit(String name) {
    recent.remove(name);
    recent.insert(0, name);
  }
}

/// One minus mean absolute deviation divided by the mean, floored at zero.
int? consistency(List<MonthFlow> closed) {
  if (closed.length < 3) return null;
  final total = closed.fold<BigInt>(
    BigInt.zero,
    (a, b) => a + BigInt.from(b.incoming),
  );
  if (total == BigInt.zero) return null;
  final count = BigInt.from(closed.length);
  final error = closed.fold<BigInt>(
    BigInt.zero,
    (a, b) => a + (BigInt.from(b.incoming) * count - total).abs(),
  );
  return (100 - (error * BigInt.from(100) ~/ (total * count)).toInt()).clamp(
    0,
    100,
  );
}

List<({String month, int actual, int estimate})> rollingChecks(
  List<MonthFlow> closed,
) {
  final result = <({String month, int actual, int estimate})>[];
  for (var i = 0; i + 3 < closed.length; i++) {
    final group = closed.sublist(i, i + 4);
    if (group.any((m) => m.incoming == 0 && m.outgoing == 0)) {
      continue;
    }
    int mean(int Function(MonthFlow) f) =>
        (group
                    .skip(1)
                    .fold<BigInt>(
                      BigInt.zero,
                      (a, b) => a + BigInt.from(f(b)),
                    ) ~/
                BigInt.from(3))
            .toInt();
    result.add((
      month: group.first.month,
      actual: group.first.net,
      estimate: mean((m) => m.incoming) - mean((m) => m.outgoing),
    ));
  }
  return result;
}

({int income, int expenses, int net, int count})? combinedForecast(
  Iterable<ProfileReport> reports,
  int months,
  int decline,
) {
  if (months < 1 || months > 12 || decline < 0 || decline > 100) return null;
  var income = 0, expenses = 0, count = 0;
  const limit = 9007199254740991;
  for (final r in reports) {
    if (r.forecastIncome == null || r.forecastExpenses == null) continue;
    income += r.forecastIncome!;
    expenses += r.forecastExpenses!;
    if (income < 0 ||
        expenses < 0 ||
        income > limit ~/ months ||
        expenses > limit ~/ months) {
      return null;
    }
    count++;
  }
  if (count == 0) return null;
  income *= months;
  expenses *= months;
  final factor = 100 - decline;
  income = income ~/ 100 * factor + (income % 100 * factor + 50) ~/ 100;
  return (
    income: income,
    expenses: expenses,
    net: income - expenses,
    count: count,
  );
}
