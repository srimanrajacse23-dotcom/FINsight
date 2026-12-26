import 'package:finsight/finance/data/demo_repository.dart';
import 'package:finsight/finance/domain/ledger.dart';
import 'package:finsight/finance/domain/money.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/domain/purchase.dart';
import 'package:finsight/finance/state/finance.dart';
import 'package:finsight/shared/navigation/dashboard_tab.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/finsight_test_utils.dart';

final start = DateTime.utc(2026, 1);
final end = DateTime.utc(2026, 2);
final money = MonetaryAmount.new;
Transaction entry(
  String id,
  TransactionType type,
  int value, {
  String? to,
  String? refund,
  String? bill,
  DateTime? date,
  TransactionStatus status = TransactionStatus.posted,
}) => Transaction(
  id: id,
  accountId: 'a',
  type: type,
  amount: money(value),
  date: date ?? start,
  title: id,
  category: 'Other',
  destinationId: to,
  expenseId: refund,
  status: status,
  occurrenceId: bill,
  source: bill == null ? TransactionSource.manual : TransactionSource.recurring,
);
FinancialSnapshot calculate(
  List<Transaction> rows, {
  List<BillOccurrence> bills = const [],
  String owner = 'p',
  int limit = 500,
}) => FinancialSnapshot.calculate(
  profile: const FinancialProfile('p', 'user', ProfileType.business),
  accounts: [
    FinancialAccount('a', owner, AccountType.bank, money(1000)),
    FinancialAccount('b', 'p', AccountType.cash, money(0)),
  ],
  transactions: rows,
  period: Budget('p', money(limit), start, end),
  bills: bills,
);

void main() {
  test('exact arithmetic, signed grouping, currency and portable bounds', () {
    expect(parseAmount('1250.75')!.minor, 125075);
    expect(money(10).currency.code, 'INR');
    expect(formatRupees(money(-123456789)), '-₹12,34,567.89');
    expect(formatRupees(money(1) + money(2)), '₹0.03');
    expect(() => money(9007199254740991) + money(1), throwsRangeError);
    expect(() => entry('x', TransactionType.income, -1), throwsArgumentError);
  });
  test('a transfer only moves balances between owned accounts', () {
    final s = calculate([entry('t', TransactionType.transfer, 101, to: 'b')]);
    expect(s.balances['a']!.minor, 899);
    expect(s.balances['b']!.minor, 101);
    expect(s.totalBalance.minor, 1000);
    expect(s.cashflow.income.minor, 0);
    expect(s.cashflow.expenses.minor, 0);
    expect(
      () =>
          calculate([entry('t', TransactionType.transfer, 101, to: 'unknown')]),
      throwsArgumentError,
    );
    expect(
      () => entry('t', TransactionType.transfer, 101, to: 'a'),
      throwsArgumentError,
    );
    expect(() => calculate([], owner: 'other'), throwsArgumentError);
  });
  test('refunds restore budget without creating income and require a valid original', () {
    final cost = entry('e', TransactionType.expense, 400);
    final refund = entry('r', TransactionType.refund, 150, refund: 'e');
    final s = calculate([refund, cost]);
    expect(s.cashflow.income.minor, 0);
    expect(s.cashflow.expenses.minor, 250);
    expect(s.budget.remaining.minor, 250);
    expect(s.totalBalance.minor, 750);
    expect(() => calculate([refund]), throwsArgumentError);
    expect(
      () => calculate([
        cost,
        refund,
        entry('r2', TransactionType.refund, 251, refund: 'e'),
      ]),
      throwsArgumentError,
    );
    expect(() => calculate([cost, cost]), throwsArgumentError);
  });
  test('only posted rows affect balances and period is half open', () {
    final s = calculate([
      for (final status in TransactionStatus.values)
        entry(status.name, TransactionType.income, 100, status: status),
      entry('later', TransactionType.expense, 80, date: end),
    ]);
    expect(s.totalBalance.minor, 1020);
    expect(s.cashflow.net.minor, 100);
    expect(s.budget.spent.minor, 0);
    expect(s.recentTransactions.length, 2);
  });
  test('reserve unpaid bills once and reject duplicate settlements', () {
    final bills = [BillOccurrence('bill', 'p', money(100), start)];
    final before = calculate([], bills: bills);
    final paid = entry('payment', TransactionType.expense, 100, bill: 'bill');
    final after = calculate([paid], bills: bills);
    expect(before.safeToSpend.minor, 400);
    expect(after.safeToSpend.minor, 400);
    expect(after.budget.remaining.minor, 400);
    expect(
      () => calculate([
        paid,
        entry('duplicate', TransactionType.expense, 100, bill: 'bill'),
      ], bills: bills),
      throwsArgumentError,
    );
    expect(PurchaseImpact(before, money(401)).allowance.minor, -1);
    expect(() => PurchaseImpact(before, money(0)), throwsArgumentError);
  });
  test('zero limit and overspend remain visible without division by zero', () {
    expect(calculate([], limit: 0).budget.usedFraction, 0);
    final s = calculate([entry('e', TransactionType.expense, 1)], limit: 0);
    expect(s.budget.isOverBudget, isTrue);
    expect(s.budget.usedFraction, 1);
    expect(s.budget.remaining.minor, -1);
  });
  test(
    'month-start demo ledger reconciles and repository reads are immutable',
    () async {
      final repo = DemoRepository(DateTime(2026, 1));
      final history = await repo.transactions();
      expect(history.clear, throwsUnsupportedError);
      final s = await repo.snapshot();
      expect(s.totalBalance.minor, 18425000);
      expect(s.cashflow.income.minor, 6200000);
      expect(s.cashflow.expenses.minor, 3845000);
      expect(s.safeToSpend.minor, 980000);
      expect(s.balances.clear, throwsUnsupportedError);
    },
  );
  test('shared provider caches one snapshot until refreshed', () async {
    final container = ProviderContainer.test(
      overrides: [
        financeRepositoryProvider.overrideWithValue(DemoRepository(start)),
      ],
    );
    final first = await container.read(snapshotProvider.future);
    expect(await container.read(snapshotProvider.future), same(first));
    expect(
      await container.refresh(snapshotProvider.future),
      isNot(same(first)),
    );
  });
  testWidgets('Track, Home and Plan share one snapshot across tab changes', (
    tester,
  ) async {
    await pumpFinSight(tester, initialLocation: '/dashboard/personal/home');
    final container = ProviderScope.containerOf(
      tester.element(find.text('Home').first),
      listen: false,
    );
    final snapshot = await container.read(snapshotProvider.future);
    expect(find.text(formatRupees(snapshot.totalBalance)), findsOneWidget);
    await tapTab(tester, DashboardTab.track);
    expect(find.text('Rent'), findsOneWidget);
    await tapTab(tester, DashboardTab.plan);
    expect(find.text(formatRupees(snapshot.safeToSpend)), findsOneWidget);
    expect(await container.read(snapshotProvider.future), same(snapshot));
  });
}
