import '../models/dashboard_transaction.dart';

/// Formats amounts using the Indian numbering system.
String formatRupees(double amount, {int decimals = 2}) {
  final isNegative = amount < 0;
  final fixed = amount.abs().toStringAsFixed(decimals);
  final parts = fixed.split('.');

  final integerPart = parts[0];
  final decimalPart = parts.length > 1 ? '.${parts[1]}' : '';

  String formattedInteger;

  if (integerPart.length <= 3) {
    formattedInteger = integerPart;
  } else {
    final lastThree = integerPart.substring(integerPart.length - 3);
    final remaining = integerPart.substring(0, integerPart.length - 3);

    final groups = <String>[];

    for (var i = remaining.length; i > 0; i -= 2) {
      final start = i - 2 < 0 ? 0 : i - 2;
      groups.insert(0, remaining.substring(start, i));
    }

    formattedInteger = '${groups.join(',')},$lastThree';
  }

  return '${isNegative ? '-₹' : '₹'}$formattedInteger$decimalPart';
}

class CashflowSummaryData {
  const CashflowSummaryData({required this.income, required this.expenses});

  final double income;
  final double expenses;

  double get net => income - expenses;
}

class BudgetData {
  const BudgetData({required this.monthlyBudget, required this.spent});

  final double monthlyBudget;
  final double spent;

  double get remaining => monthlyBudget - spent;

  bool get isOverBudget => spent > monthlyBudget;

  double get usedFraction {
    if (monthlyBudget <= 0) return spent > 0 ? 1.0 : 0.0;

    return (spent / monthlyBudget).clamp(0.0, 1.0).toDouble();
  }

  double get percentUsed {
    if (monthlyBudget <= 0) return spent > 0 ? 100.0 : 0.0;

    return (spent / monthlyBudget) * 100;
  }
}

class HealthScoreData {
  const HealthScoreData({
    required this.score,
    required this.status,
    required this.explanation,
  });

  final int score;
  final String status;
  final String explanation;
}

class PersonalDashboardData {
  PersonalDashboardData({
    required this.totalBalance,
    required this.safeToSpend,
    required this.cashflow,
    required this.budget,
    required this.health,
    required List<DashboardTransaction> recentTransactions,
  }) : recentTransactions = List.unmodifiable(recentTransactions);

  final double totalBalance;
  final double safeToSpend;
  final CashflowSummaryData cashflow;
  final BudgetData budget;
  final HealthScoreData health;
  final List<DashboardTransaction> recentTransactions;

  static const String simulatedNote = 'Simulated demo data · No real money';

  factory PersonalDashboardData.demo({DateTime? now}) {
    final today = now ?? DateTime.now();

    return PersonalDashboardData(
      totalBalance: 184250.00,
      safeToSpend: 9800.00,
      cashflow: const CashflowSummaryData(income: 62000.00, expenses: 38450.00),
      budget: const BudgetData(monthlyBudget: 50000.00, spent: 38450.00),
      health: const HealthScoreData(
        score: 72,
        status: 'Good',
        explanation:
            'Your spending is within budget. Keep monitoring '
            'your expenses to maintain healthy financial habits.',
      ),
      recentTransactions: [
        DashboardTransaction(
          id: 'TXN001',
          title: 'Grocery Store',
          category: 'Shopping',
          amount: 1240.50,
          type: TransactionType.expense,
          date: today.subtract(const Duration(hours: 2)),
        ),
        DashboardTransaction(
          id: 'TXN002',
          title: 'Metro Travel',
          category: 'Transport',
          amount: 180.00,
          type: TransactionType.expense,
          date: today.subtract(const Duration(hours: 5)),
        ),
        DashboardTransaction(
          id: 'TXN003',
          title: 'Cafe Coffee',
          category: 'Food & Dining',
          amount: 640.00,
          type: TransactionType.expense,
          date: today.subtract(const Duration(days: 1)),
        ),
        DashboardTransaction(
          id: 'TXN004',
          title: 'Freelance Payment',
          category: 'Income',
          amount: 4000.00,
          type: TransactionType.income,
          date: today.subtract(const Duration(days: 2)),
        ),
        DashboardTransaction(
          id: 'TXN005',
          title: 'Subscription',
          category: 'Entertainment',
          amount: 499.00,
          type: TransactionType.expense,
          date: today.subtract(const Duration(days: 3)),
        ),
        DashboardTransaction(
          id: 'TXN006',
          title: 'Salary Credit',
          category: 'Salary',
          amount: 58000.00,
          type: TransactionType.income,
          date: today.subtract(const Duration(days: 5)),
        ),
      ],
    );
  }
}
