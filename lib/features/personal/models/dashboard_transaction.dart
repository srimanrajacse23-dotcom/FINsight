import 'package:flutter/foundation.dart';

enum TransactionType { income, expense }

@immutable
class DashboardTransaction {
  const DashboardTransaction({
    required this.id,
    required this.title,
    required this.category,
    required this.amount,
    required this.type,
    required this.date,
  });

  final String id;
  final String title;
  final String category;
  final double amount;
  final TransactionType type;
  final DateTime date;

  bool get isIncome => type == TransactionType.income;

  bool get isExpense => type == TransactionType.expense;
}
