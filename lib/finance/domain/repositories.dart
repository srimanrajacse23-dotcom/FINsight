import 'ledger.dart';
import 'profile.dart';

/// One repository instance per authorised profile. The summary must be
/// consistent across all four collections at the instant of reading.
abstract interface class AccountRepository {
  Future<List<FinancialAccount>> accounts();
}

abstract interface class TransactionRepository {
  Future<List<Transaction>> transactions();
}

abstract interface class BudgetRepository {
  Future<Budget> budget();
}

abstract interface class BillRepository {
  Future<List<BillOccurrence>> bills();
}

abstract interface class FinancialSummaryRepository {
  Future<FinancialSnapshot> snapshot();
}

abstract interface class FinanceRepository
    implements
        AccountRepository,
        TransactionRepository,
        BudgetRepository,
        BillRepository,
        FinancialSummaryRepository {
  FinancialProfile get profile;
  bool get isDemo;
}
