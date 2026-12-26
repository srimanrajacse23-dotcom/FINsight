import 'package:finsight/finance/data/demo_repository.dart';
import 'package:finsight/finance/domain/ledger.dart';
import 'package:finsight/finance/domain/money.dart';
import 'package:finsight/finance/domain/transactions.dart';
import 'package:finsight/finance/state/finance.dart';
import 'package:finsight/shared/navigation/dashboard_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/finsight_test_utils.dart';

void main() {
  final today = DateTime(2024, 4, 22);
  TransactionDraft draft(
    int minor, {
    bool income = false,
    String account = 'cash',
    String title = 'Lunch',
    DateTime? date,
  }) => TransactionDraft(
    type: income ? TransactionType.income : TransactionType.expense,
    amount: MonetaryAmount(minor),
    accountId: account,
    category: income ? 'Salary' : 'Food & Dining',
    date: date ?? today,
    description: title,
    merchant: 'Market',
  );
  late DemoRepository repo;
  setUp(() => repo = DemoRepository(today));
  test('income and expenses reconcile through edit and reversal', () async {
    await repo.create(draft(100000, income: true), requestId: 'a');
    await repo.create(draft(50000), requestId: 'b');
    final before = await repo.snapshot();
    expect(before.balances['cash']!.minor, 50000);
    expect(before.cashflow.income.minor, 6300000);
    expect(before.cashflow.expenses.minor, 3895000);
    expect(before.budget.remaining.minor, 1105000);
    expect(before.safeToSpend.minor, 930000);
    final original = await repo.transaction('manual-b');
    await repo.edit(original, draft(50001, account: 'bank'));
    final changed = await repo.snapshot();
    expect(changed.balances['cash']!.minor, 100000);
    expect(changed.totalBalance.minor, 18474999);
    await expectLater(repo.edit(original, draft(1)), throwsStateError);
    final current = await repo.transaction(original.id);
    await repo.reverse(current);
    await expectLater(repo.reverse(current), throwsStateError);
    await expectLater(
      repo.reverse(await repo.transaction(original.id)),
      throwsStateError,
    );
    await repo.reverse(await repo.transaction('manual-a'));
    final after = await repo.snapshot();
    expect(after.totalBalance.minor, 18425000);
    expect(after.safeToSpend.minor, 980000);
    expect(after.history.length, 9);
    expect(after.recentTransactions.length, 7);
  });
  test('invalid commands and duplicate keys cannot partially commit', () async {
    await repo.create(draft(1), requestId: 'one');
    final row = await repo.transaction('manual-one');
    await expectLater(
      repo.create(draft(2), requestId: 'one'),
      throwsStateError,
    );
    for (final invalid in [
      draft(0),
      draft(-1),
      draft(1, account: 'missing'),
      draft(1, title: '   '),
      draft(1, date: DateTime(2100)),
    ]) {
      await expectLater(repo.edit(row, invalid), throwsArgumentError);
    }
    expect(await repo.transaction(row.id), same(row));
    expect((await repo.snapshot()).totalBalance.minor, 18424999);
  });
  test('merchant, date, category, account, type and sorting combine', () async {
    await repo.create(
      draft(100, date: DateTime(2024, 3, 10)),
      requestId: 'march',
    );
    await repo.create(draft(200, income: true), requestId: 'april');
    expect((await repo.snapshot()).budget.remaining.minor, 1155000);
    final result = await repo.transactions(
      query: TransactionQuery(
        search: 'MaRkEt',
        category: 'Food & Dining',
        type: TransactionType.expense,
        accountId: 'cash',
        from: DateTime(2024, 3, 10),
        until: DateTime(2024, 3, 11),
      ),
    );
    expect(result.single.id, 'manual-march');
    expect(
      (await repo.transactions(query: const TransactionQuery(oldest: true)))
          .first
          .id,
      'manual-march',
    );
    expect(
      await repo.transactions(
        query: const TransactionQuery(search: 'Market', accountId: 'bank'),
      ),
      isEmpty,
    );
  });
  test(
    'concurrent submission is blocked and snapshot refreshes after success',
    () async {
      final container = ProviderContainer.test(
        overrides: [financeRepositoryProvider.overrideWithValue(repo)],
      );
      final before = await container.read(snapshotProvider.future);
      final commands = container.read(transactionCommandsProvider);
      final first = commands.submit(
        (r) => r.create(draft(50000), requestId: '1'),
      );
      await expectLater(
        commands.submit((r) => r.create(draft(50000), requestId: '2')),
        throwsStateError,
      );
      await first;
      final after = await container.read(snapshotProvider.future);
      expect(after.totalBalance.minor, before.totalBalance.minor - 50000);
      await expectLater(
        commands.submit((r) => r.create(draft(0), requestId: '3')),
        throwsArgumentError,
      );
      expect(await container.read(snapshotProvider.future), same(after));
    },
  );
  testWidgets(
    'Home creates an expense, Plan updates, Track edits and reverses',
    (tester) async {
      await pumpFinSight(
        tester,
        initialLocation: '/dashboard/personal/home',
        size: TestSizes.desktop,
      );
      Future<void> tap(String text) async {
        final target = find.text(text).last;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Add Expense');
      await tap('Save transaction');
      expect(find.text('Enter a description'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), '500');
      await tester.enterText(find.byType(TextFormField).at(1), 'Test meal');
      await tap('Save transaction');
      expect(find.text('₹1,83,750.00'), findsOneWidget);
      await tapTab(tester, DashboardTab.plan);
      expect(find.text('₹9,300.00'), findsOneWidget);
      await tapTab(tester, DashboardTab.track);
      await tap('Test meal');
      await tap('Edit');
      await tester.enterText(find.byType(TextFormField).at(1), 'Edited meal');
      await tap('Save changes');
      await tap('Edited meal');
      await tap('Reverse');
      await tap('Confirm reversal');
      expect(find.textContaining('REVERSED'), findsOneWidget);
      await tapTab(tester, DashboardTab.home);
      expect(find.text('₹1,84,250.00'), findsOneWidget);
    },
  );

  testWidgets(
    'mobile Track adds income, searches merchant and clears filters',
    (tester) async {
      await pumpFinSight(
        tester,
        initialLocation: '/dashboard/personal/track',
        size: TestSizes.smallMobile,
      );
      Future<void> tap(String label) async {
        final target = find.text(label).last;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Add Income');
      await tester.enterText(find.byType(TextFormField).first, '250.75');
      await tester.enterText(find.byType(TextFormField).at(1), 'Bonus');
      await tester.enterText(find.byType(TextFormField).at(2), 'Acme');
      await tap('Save transaction');
      await tester.enterText(find.byType(TextField).first, 'acme');
      await tester.pumpAndSettle();
      expect(find.text('Bonus'), findsOneWidget);
      expect(find.text('Rent'), findsNothing);
      await tap('Clear filters');
      await tap('Newest first');
      expect(find.text('Oldest first'), findsOneWidget);
      await tap('Filters');
      expect(find.text('Date range'), findsOneWidget);
      await tapTab(tester, DashboardTab.home);
      expect(find.text('₹1,84,500.75'), findsOneWidget);
    },
  );
}
