import 'money.dart';
import 'planning.dart';
import 'tools.dart';

typedef Obligation = ({
  String id,
  String name,
  int amount,
  Frequency frequency,
  DateTime due,
  bool paused,
  bool annual,
  String? pending,
});

typedef RepeatCandidate = ({
  String name,
  int amount,
  Frequency frequency,
  DateTime due,
  List<String> history,
  String evidence,
});

class DebtPlan {
  const DebtPlan({
    required this.id,
    required this.name,
    required this.outstanding,
    required this.payment,
    required this.rate,
    required this.interest,
    required this.count,
    required this.next,
    required this.stopped,
  });
  final String id, name;
  final int outstanding, payment, rate, interest, count;
  final Obligation? next;
  final bool stopped;
}

typedef PersonalPlan = ({
  List<DebtPlan> debts,
  List<Obligation> renewals,
  List<RepeatCandidate> suggestions,
});

int annualCost(List<Obligation> items) {
  var total = MonetaryAmount(0);
  for (final item in items) {
    // A reopened predecessor is owed once. Its renewal is already separate.
    if (item.paused || !item.annual) continue;
    final factor = switch (item.frequency) {
      Frequency.once => 0,
      Frequency.weekly => 52,
      Frequency.monthly => 12,
      Frequency.quarterly => 4,
      Frequency.yearly => 1,
    };
    total += MonetaryAmount(item.amount * factor);
  }
  return total.minor;
}

int parseApr(String raw) {
  if (RegExp(r'^0(?:\.0{1,2})?$').hasMatch(raw)) return 0;
  final n = parseAmount(raw)?.minor;
  if (n == null || n > 10000) {
    throw ArgumentError(
      'Use an annual rate from 0 to 100% with up to two decimals.',
    );
  }
  return n;
}

MonetaryAmount emergencyTarget(MonetaryAmount monthly, int months) {
  if (months < 1 ||
      months > 12 ||
      monthly.minor < 1 ||
      monthly.minor > 999999999999 ~/ months) {
    throw ArgumentError('Check the monthly costs and choose 1 to 12 months.');
  }
  return MonetaryAmount(monthly.minor * months);
}

enum Priority { avalanche, snowball }

typedef Payoff = ({int months, int interest, String first});

/// Fixed monthly envelope. Pay each scheduled amount, then direct leftover
/// cash to the preferred debt. A closed loan releases its payment next month.
Payoff comparePayoff(List<DebtPlan> active, int extra, Priority priority) {
  if (active.isEmpty || extra < 0 || extra > 999999999999) {
    throw ArgumentError('Check the debt list and extra payment.');
  }
  final balances = {for (final d in active) d: d.outstanding};
  final budget = active.fold(
    MonetaryAmount(extra),
    (sum, d) => sum + MonetaryAmount(d.payment),
  );
  var interest = MonetaryAmount(0);
  String? first;
  for (var month = 1; month <= 480; month++) {
    final order = balances.keys.toList()
      ..sort((a, b) {
        final rate = b.rate.compareTo(a.rate);
        final size = balances[a]!.compareTo(balances[b]!);
        if (priority == Priority.avalanche && rate != 0) return rate;
        if (size != 0) return size;
        if (rate != 0) return rate;
        return a.id.compareTo(b.id);
      });
    first ??= order.first.name;
    var cash = budget.minor;
    for (final d in order) {
      final charge = monthlyInterest(balances[d]!, d.rate);
      interest += MonetaryAmount(charge);
      final owed = balances[d]! + charge;
      final paid = d.payment.clamp(0, owed);
      balances[d] = owed - paid;
      cash -= paid;
    }
    for (final d in order) {
      final paid = cash.clamp(0, balances[d]!);
      balances[d] = balances[d]! - paid;
      cash -= paid;
    }
    balances.removeWhere((d, n) => n == 0);
    if (balances.isEmpty) {
      return (months: month, interest: interest.minor, first: first);
    }
  }
  throw ArgumentError(
    'Check the payment amounts. This simulation covers up to 480 months.',
  );
}
