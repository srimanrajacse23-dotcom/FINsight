import 'studio.dart';

/// Hours are grouped by the work date supplied by the India-calendar ledger.
/// UTC is only used for calendar arithmetic, so a browser's DST cannot move a date.
String freelancePeriod(String day, {required bool weekly}) {
  if (!weekly) return day.substring(0, 7);
  final date = DateTime.parse('${day}T00:00:00Z');
  return date
      .subtract(Duration(days: date.weekday - DateTime.monday))
      .toIso8601String()
      .substring(0, 10);
}

Map<String, List<StudioRow>> freelanceSheets(
  Iterable<StudioRow> entries, {
  required bool weekly,
}) {
  final groups = <String, List<StudioRow>>{};
  for (final t in entries) {
    final key = freelancePeriod(t.text('day'), weekly: weekly);
    (groups[key] ??= []).add(t);
  }
  for (final group in groups.values) {
    group.sort((a, b) => b.text('day').compareTo(a.text('day')));
  }
  return groups;
}

int? realizedHourlyRate(int received, int minutes) {
  if (minutes <= 0) return null;
  final result =
      BigInt.from(received) * BigInt.from(60) ~/ BigInt.from(minutes);
  if (result.abs() > BigInt.from(9007199254740991)) return null;
  return result.toInt();
}

typedef FreelancePlan = ({int quote, int tax, int reserve});

/// A user-defined scenario only. Round the percentage up to the next paise.
FreelancePlan freelancePlan({
  required int minutes,
  required int hourly,
  required int costs,
  required int percent,
  required int essential,
  required int months,
}) {
  if (minutes < 1 ||
      minutes > 1000000 ||
      hourly < 1 ||
      costs < 0 ||
      percent < 0 ||
      percent > 100 ||
      essential < 0 ||
      months < 1 ||
      months > 120) {
    throw ArgumentError(
      'Check minutes, amounts, reserve percentage and months.',
    );
  }
  final quote = hourlyPrice(minutes, hourly) + costs;
  if (quote > 999999999999) {
    throw ArgumentError('Quote exceeds the invoice limit.');
  }
  return (
    quote: quote,
    tax: ((quote - costs) * percent + 99) ~/ 100,
    reserve: essential * months,
  );
}

List<({StudioRow client, int received, int percentage})> clientMix(
  StudioBook book,
) {
  final receipts = <String, int>{};
  for (final project in book.all('items')) {
    final client = project.text('party');
    if (client.isNotEmpty) {
      receipts[client] = (receipts[client] ?? 0) + project.n('paid');
    }
  }
  final total = receipts.values.fold<int>(0, (a, b) => a + b);
  if (total == 0) return [];
  final mix = [
    for (final c in book.all('people'))
      if ((receipts[c.id] ?? 0) > 0)
        (
          client: c,
          received: receipts[c.id]!,
          percentage:
              ((BigInt.from(receipts[c.id]!) * BigInt.from(100) +
                          BigInt.from(total ~/ 2)) ~/
                      BigInt.from(total))
                  .toInt(),
        ),
  ];
  return mix..sort((a, b) => b.received.compareTo(a.received));
}
