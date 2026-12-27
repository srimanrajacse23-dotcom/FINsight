import 'ledger.dart';
import 'statement.dart';

import 'money.dart';
import 'planning.dart';
import 'profile.dart';
import 'transactions.dart';

/// One repository instance per authorised profile. The summary must be
/// consistent across all four collections at the instant of reading.
abstract interface class AccountRepository {
  Future<List<FinancialAccount>> accounts();
}

abstract interface class TransactionRepository {
  Future<List<Transaction>> transactions({
    TransactionQuery query = const TransactionQuery(),
  });
  Future<Transaction> transaction(String id);
  Future<void> create(TransactionDraft draft, {required String requestId});
  Future<void> edit(Transaction original, TransactionDraft draft);
  Future<void> reverse(Transaction original);
}

abstract interface class BudgetRepository {
  Future<Budget> budget();
  Future<void> setBudget(
    MonetaryAmount limit,
    Map<String, MonetaryAmount> allocations,
  );
  Future<void> archiveBudget();
}

abstract interface class BillRepository {
  Future<List<BillOccurrence>> bills();
  Future<void> saveBill(BillOccurrence bill, {bool edit = false});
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
  Future<void> saveGoal(SavingsGoal goal);
  Future<void> contribute(String goalId, MonetaryAmount amount);
  Future<void> addPolicy(Policy policy);
  Future<void> review(Payment payment);
  Future<void> resolve(String id, {bool cancel = false});
  FinancialProfile get profile;
  bool get isDemo;
}

typedef TransactionPage = ({List<Transaction> rows, bool more, int? total});

abstract interface class HistoryRepository {
  Future<TransactionPage> searchHistory(
    TransactionQuery query,
    int offset,
    String version,
  );
}

typedef PaymentPage = ({List<Payment> rows, int total});

abstract interface class PaymentHistoryRepository {
  Future<List<BillOccurrence>> schedulePage(String version, int offset);
  Future<PaymentPage> paymentPage(
    String version,
    int offset, {
    required bool billsOnly,
  });
  Future<Payment> paymentDetails(String id);
}

abstract interface class StatementRepository {
  Future<void> transfer(
    String id,
    String source,
    String destination,
    MonetaryAmount amount,
    String note,
    DateTime date,
  );
  Future<int> closingBalance(String account, String day);
  Future<void> splitExpense(
    TransactionDraft draft,
    String requestId,
    String category,
    MonetaryAmount second,
  );
  Future<void> importRows(String account, List<ImportLine> rows);
}
