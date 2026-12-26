import 'money.dart';
import 'ledger.dart';

class PurchaseImpact {
  PurchaseImpact(FinancialSnapshot data, MonetaryAmount cost)
    : balance = data.totalBalance - cost,
      budget = data.budget.remaining - cost,
      allowance = data.safeToSpend - cost {
    if (cost.minor <= 0) throw ArgumentError('Invalid purchase');
  }
  final MonetaryAmount balance, budget, allowance;

  String get assessment {
    if (balance.minor < 0) return 'Insufficient balance';
    if (budget.minor < 0) return 'Over monthly budget';
    if (allowance.minor < 0) return 'Above safe-to-spend amount';
    if (allowance.minor == 0 || budget.minor == 0 || balance.minor == 0) {
      return 'At your limit';
    }
    return 'Within all three limits';
  }
}
