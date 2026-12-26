import '../data/personal_dashboard_data.dart';

int? parsePaise(String input) {
  final match = RegExp(r'^(\d{1,10})(?:\.(\d{1,2}))?$')
      .firstMatch(input.trim());
  if (match == null) return null;
  final value =
      int.parse(match[1]!) * 100 + int.parse((match[2] ?? '').padRight(2, '0'));
  return value > 0 ? value : null;
}

class PurchaseImpact {
  PurchaseImpact(PersonalDashboardData data, int costPaise)
    : balance = (data.totalBalance * 100).round() - costPaise,
      budget =
          (data.budget.monthlyBudget * 100).round() -
          (data.budget.spent * 100).round() -
          costPaise,
      allowance = (data.safeToSpend * 100).round() - costPaise;

  final int balance;
  final int budget;
  final int allowance;

  String get assessment {
    if (balance < 0) return 'Insufficient balance';
    if (budget < 0) return 'Over monthly budget';
    if (allowance < 0) return 'Above safe-to-spend amount';
    if (allowance == 0 || budget == 0 || balance == 0) return 'At your limit';
    return 'Within all three limits';
  }
}
