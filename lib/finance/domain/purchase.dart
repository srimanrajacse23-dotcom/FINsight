import 'money.dart';
import 'ledger.dart';

class PurchaseImpact {
  PurchaseImpact(FinancialSnapshot data, MonetaryAmount cost)
    : active = data.period.active,
      balance = data.totalBalance - cost,
      budget = data.budget.remaining - cost,
      allowance = data.safeToSpend - cost {
    if (cost.minor <= 0) throw ArgumentError('Invalid purchase');
  }
  final bool active;
  String get verdict =>
      balance.minor < 0 || (active && budget.minor < 0) || allowance.minor < 0
      ? 'Not recommended based on current budget'
      : allowance.minor == 0 || !active
      ? 'Affordable with caution'
      : 'Affordable';
  String get reason => !active && allowance.minor >= 0
      ? 'No active budget. Only available funds and reserves were checked.'
      : assessment;
  final MonetaryAmount balance, budget, allowance;

  String get assessment {
    if (balance.minor < 0) return 'Insufficient balance';
    if (active && budget.minor < 0) return 'Over monthly budget';
    if (allowance.minor < 0) return 'Above safe-to-spend amount';
    if (allowance.minor == 0 || budget.minor == 0 || balance.minor == 0) {
      return 'At your limit';
    }
    return 'Within all three limits';
  }
}
