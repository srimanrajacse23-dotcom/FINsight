import 'dart:convert';

import 'package:finsight/features/personal/plan/policy_image.dart';

import 'dart:typed_data';

import 'package:finsight/finance/data/demo_repository.dart';
import 'package:finsight/finance/domain/insights.dart';
import 'package:finsight/finance/domain/ledger.dart';
import 'package:finsight/finance/domain/money.dart';
import 'package:finsight/finance/domain/planning.dart';
import 'package:finsight/finance/domain/transactions.dart';
import 'package:finsight/shared/navigation/dashboard_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/finsight_test_utils.dart';

void main() {
  final m = MonetaryAmount.new;
  final now = DateTime.now();
  late DemoRepository repo;
  setUp(() => repo = DemoRepository(now));
  Payment payment(String id, {String? bill, String account = 'bank'}) =>
      Payment(
        id,
        account,
        'Sample',
        'Test payment',
        m(bill == null ? 100000 : 175000),
        now,
        billId: bill,
      );
  TransactionDraft entry(int value, {DateTime? date, bool income = false}) =>
      TransactionDraft(
        type: income ? TransactionType.income : TransactionType.expense,
        amount: m(value),
        accountId: 'bank',
        category: income ? 'Income' : 'Shopping',
        date: date ?? now,
        description: 'Entry',
      );
  test(
    'payments post once, retain history and reconcile on reversal',
    () async {
      await repo.review(payment('p'));
      expect((await repo.snapshot()).totalBalance.minor, 18425000);
      await repo.resolve('p');
      final s = await repo.snapshot();
      expect(s.plan.payments.single.status, PaymentStatus.successful);
      expect(s.totalBalance.minor, 18325000);
      expect(s.cashflow.expenses.minor, 3945000);
      final row = await repo.transaction('p');
      expect(row.editable, false);
      await expectLater(repo.resolve('p'), throwsStateError);
      await repo.reverse(row);
      final after = await repo.snapshot();
      expect(after.plan.payments.single.status, PaymentStatus.reversed);
      expect(after.totalBalance.minor, 18425000);
    },
  );
  test('failed and cancelled simulations never post', () async {
    await repo.review(payment('cash', account: 'cash'));
    await repo.resolve('cash');
    await repo.review(payment('cancel'));
    await repo.resolve('cancel', cancel: true);
    final s = await repo.snapshot();
    expect(s.plan.payments.map((p) => p.status), [
      PaymentStatus.cancelled,
      PaymentStatus.failed,
    ]);
    expect(s.history.length, 7);
    expect(s.totalBalance.minor, 18425000);
  });
  test(
    'bill settlement, duplicate prevention, recurrence and reopening',
    () async {
      await repo.review(payment('one', bill: 'utilities'));
      await expectLater(
        repo.review(payment('two', bill: 'utilities')),
        throwsStateError,
      );
      await repo.resolve('one');
      final s = await repo.snapshot();
      expect(s.paid('utilities'), true);
      expect(s.upcoming.single.id, 'utilities+');
      expect(s.reserved.minor, 0);
      expect(s.budget.remaining.minor, 980000);
      expect(s.safeToSpend.minor, 980000);
      await expectLater(
        repo.review(payment('two', bill: 'utilities')),
        throwsStateError,
      );
      await repo.reverse(await repo.transaction('one'));
      expect((await repo.snapshot()).reserved.minor, 175000);
      await repo.review(payment('three', bill: 'utilities'));
      await repo.resolve('three');
      expect((await repo.bills()).length, 2);
    },
  );
  test('month-end anchor and weekly reserves survive edits', () async {
    final id = repo.profile.id;
    final jan = BillOccurrence(
      'x',
      id,
      m(100),
      DateTime(2024, 1, 31).toUtc(),
      frequency: Frequency.monthly,
    );
    expect(jan.next().due.toLocal().day, 29);
    expect(jan.next().next().due.toLocal().day, 31);
    final due = DateTime(now.year, now.month, 1).toUtc();
    await repo.saveBill(
      BillOccurrence('weekly', id, m(100), due, frequency: Frequency.weekly),
    );
    final days = DateTime(now.year, now.month + 1, 0).day;
    expect(
      (await repo.snapshot()).reserved.minor,
      175000 + ((days + 6) ~/ 7) * 100,
    );
    await repo.saveBill(BillOccurrence('weekly', id, m(200), due), edit: true);
    expect((await repo.snapshot()).reserved.minor, 175200);
  });
  test(
    'budget lifecycle, allocations, income, expenses and category warning',
    () async {
      await repo.archiveBudget();
      expect((await repo.snapshot()).period.active, isFalse);
      await repo.setBudget(m(4500000), {
        'Shopping': m(200000),
        'Housing': m(3600000),
      });
      await repo.create(entry(50000), requestId: 'out');
      await repo.create(entry(500000, income: true), requestId: 'in');
      final s = await repo.snapshot();
      expect(s.cashflow.income.minor, 6700000);
      expect(s.totalBalance.minor, 18875000);
      expect(s.limits['Shopping']!.remaining.minor, 25950);
      expect(Insights(s).insights.join(), contains('Shopping: 87%'));
      await expectLater(
        repo.setBudget(m(5), {'Shopping': m(6)}),
        throwsArgumentError,
      );
      expect((await repo.snapshot()).budget.monthlyBudget.minor, 4500000);
      await repo.setBudget(m(6000000), {});
      expect((await repo.snapshot()).safeToSpend.minor, 1930000);
    },
  );
  test('goals reserve cash, reject excess and release on archive', () async {
    await repo.saveGoal(SavingsGoal('g', 'Trip', m(200000), now));
    await repo.contribute('g', m(100000));
    final s = await repo.snapshot();
    expect(s.plan.goals.single.progress, .5);
    expect(s.totalBalance.minor, 18425000);
    expect(s.cashflow.expenses.minor, 3845000);
    await expectLater(repo.contribute('g', m(100001)), throwsArgumentError);
    await repo.saveGoal(
      SavingsGoal(
        'g',
        'Trip',
        m(200000),
        now,
        saved: m(100000),
        archived: true,
      ),
    );
    expect((await repo.snapshot()).plan.earmarked.minor, 0);
  });
  test(
    'policies mask references, isolate bytes and validate date order',
    () async {
      final bytes = Uint8List.fromList([1, 2]);
      Policy policy(DateTime expiry) => Policy(
        provider: 'Demo',
        kind: 'Life',
        number: 'AB123456',
        premium: m(1),
        coverage: m(100),
        start: DateTime(2020),
        renewal: DateTime(2027),
        expiry: expiry,
        image: bytes,
      );
      final p = policy(DateTime(2028));
      await repo.addPolicy(p);
      bytes[0] = 3;
      expect((await repo.snapshot()).plan.policies.single.image!.first, 1);
      expect(p.masked, '•••• 3456');
      expect(p.status(DateTime(2026)), 'Active');
      expect(p.status(DateTime(2029)), 'Expired');
      expect(() => policy(DateTime(2019)), throwsArgumentError);
      await expectLater(repo.addPolicy(p), throwsStateError);
    },
  );
  test('Coach answers use the ledger and forecasts require history', () async {
    final i = Insights(await repo.snapshot());
    expect(
      i.answer('Can I afford a ₹10,000 purchase?'),
      contains('Not recommended'),
    );
    expect(i.answer('Which category costs me the most?'), contains('Housing'));
    expect(i.answer('How much did I save?'), contains('23,550'));
    expect(i.answer('What bills are upcoming?'), contains('Utilities'));
    expect(i.forecast, isNull);
    for (var k = 1; k <= 3; k++) {
      await repo.create(
        entry(100 * k, date: DateTime(now.year, now.month - k, 1)),
        requestId: 'history$k',
      );
    }
    expect(Insights(await repo.snapshot()).forecast, contains('₹2.00'));
  });
  Future<void> tap(WidgetTester tester, String label) async {
    final finder = find.text(label).last;
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester, String label, String value) async {
    final finder = find.byKey(ValueKey(label));
    await tester.ensureVisible(finder);
    await tester.enterText(finder, value);
  }

  testWidgets('Coach shortcuts show live answers and open the purchase tool', (
    tester,
  ) async {
    await pumpFinSight(tester, initialLocation: '/dashboard/personal/coach');
    await tap(tester, 'Analyse spending');
    expect(find.text('Which category costs me the most?'), findsOneWidget);
    expect(find.textContaining('Housing leads'), findsWidgets);
    await tap(tester, 'Test a purchase');
    expect(find.text('What if I buy it?'), findsOneWidget);
  });

  testWidgets('recipient shortcut preselects the payment review recipient', (
    tester,
  ) async {
    await pumpFinSight(tester, initialLocation: '/dashboard/personal/pay');
    await tap(tester, 'City Market');
    await enter(tester, 'Amount', '120');
    await enter(tester, 'Description', 'Groceries');
    await tap(tester, 'Review payment');
    expect(find.textContaining('₹120.00 to City Market'), findsOneWidget);
  });

  testWidgets('Home opens Insurance and Coach returns to the purchase tool', (
    tester,
  ) async {
    await pumpFinSight(tester, initialLocation: '/dashboard/personal/home');
    await tap(tester, 'Insurance');
    expect(find.text('Add policy'), findsOneWidget);
    await tapTab(tester, DashboardTab.coach);
    await tap(tester, 'Test a purchase');
    expect(find.text('What if I buy it?'), findsOneWidget);
  });

  testWidgets('simulate payment, pay bill, verify Track, Home and Coach', (
    tester,
  ) async {
    await pumpFinSight(
      tester,
      initialLocation: '/dashboard/personal/pay',
      size: TestSizes.desktop,
    );
    Future<void> press(String text) => tap(tester, text);
    await press('New simulation');
    await press('Review payment');
    expect(find.text('Required'), findsOneWidget);
    await enter(tester, 'Amount', '1000');
    await enter(tester, 'Description', 'Cafe order');
    await press('Review payment');
    await press('Confirm simulation');
    await press('Done');
    await tapTab(tester, DashboardTab.track);
    expect(find.text('Cafe order'), findsOneWidget);
    await tapTab(tester, DashboardTab.home);
    expect(find.text('₹1,83,250.00'), findsOneWidget);
    await tapTab(tester, DashboardTab.plan);
    await press('Bills');
    await press('Pay');
    await press('Review payment');
    await press('Confirm simulation');
    await press('Done');
    expect(find.textContaining('Paid'), findsOneWidget);
    await tapTab(tester, DashboardTab.coach);
    await press('How much did I spend this month?');
    expect(find.textContaining('₹41,200.00 this month'), findsOneWidget);
  });
  testWidgets('mobile goal and budget editor update snapshot', (tester) async {
    await pumpFinSight(tester, initialLocation: '/dashboard/personal/plan');
    Future<void> press(String text) => tap(tester, text);
    await press('Goals');
    await press('Create goal');
    await enter(tester, 'Goal name', 'Trip');
    await enter(tester, 'Target amount', '3000');
    await press('Save');
    await press('Contribute');
    await enter(tester, 'Contribution', '500');
    await press('Save');
    expect(find.text('₹500.00 of ₹3,000.00'), findsOneWidget);
    await press('Budgets');
    await press('Edit budget');
    await enter(tester, 'Monthly limit', '45000');
    await enter(tester, 'Shopping', '1500');
    await press('Save');
    expect(find.textContaining('Near limit'), findsWidgets);
    await tapTab(tester, DashboardTab.home);
    expect(find.text('₹4,800.00'), findsOneWidget);
  });
  testWidgets('small mobile all destinations', (tester) async {
    await pumpFinSight(
      tester,
      initialLocation: '/dashboard/personal/home',
      size: TestSizes.smallMobile,
    );
    for (final tab in DashboardTab.values) {
      await tapTab(tester, tab);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'income, category expense and reversal update all financial tabs',
    (tester) async {
      await pumpFinSight(
        tester,
        initialLocation: '/dashboard/personal/home',
        size: TestSizes.desktop,
      );
      Future<void> press(String text) => tap(tester, text);
      Future<void> add(String label, String amount, String title) async {
        await press(label);
        await tester.enterText(find.byType(TextFormField).at(0), amount);
        await tester.enterText(find.byType(TextFormField).at(1), title);
        await press('Save transaction');
      }

      await add('Add Income', '5000', 'Contract');
      expect(find.text('₹1,89,250.00'), findsOneWidget);
      expect(find.text('₹67,000.00'), findsOneWidget);
      await tapTab(tester, DashboardTab.plan);
      await press('Budgets');
      await press('Archive budget');
      await press('Archive');
      await press('Create budget');
      await enter(tester, 'Monthly limit', '50000');
      await enter(tester, 'Food & Dining', '1200');
      await press('Save');
      await tapTab(tester, DashboardTab.home);
      await add('Add Expense', '500', 'Test purchase');
      expect(find.text('₹1,88,750.00'), findsOneWidget);
      expect(find.text('₹9,300.00'), findsOneWidget);
      expect(find.textContaining('Food & Dining: 95%'), findsOneWidget);
      await tapTab(tester, DashboardTab.plan);
      expect(find.textContaining('95% used'), findsOneWidget);
      await press('What if');
      expect(find.text('₹11,050.00'), findsOneWidget);
      await tapTab(tester, DashboardTab.track);
      await press('Test purchase');
      await press('Reverse');
      await press('Confirm reversal');
      await tapTab(tester, DashboardTab.home);
      expect(find.text('₹1,89,250.00'), findsOneWidget);
      expect(find.text('₹9,800.00'), findsOneWidget);
      expect(find.textContaining('Food & Dining: 95%'), findsNothing);
    },
  );
  testWidgets('policy form masks the number and rejects duplicates', (
    tester,
  ) async {
    await pumpFinSight(
      tester,
      initialLocation: '/dashboard/personal/plan',
      size: TestSizes.desktop,
    );
    await tap(tester, 'Insurance');
    for (var i = 0; i < 2; i++) {
      await tap(tester, 'Add policy');
      for (final e in {
        'Provider': 'Mock',
        'Policy type': 'Home',
        'Policy number': 'DEMO1234',
        'Premium': '150',
        'Coverage': '20000',
      }.entries) {
        await enter(tester, e.key, e.value);
      }
      await tap(tester, 'Save');
      if (i == 0) {
        expect(find.textContaining('•••• 1234'), findsOneWidget);
        expect(find.textContaining('DEMO1234'), findsNothing);
      } else {
        expect(find.text('Duplicate policy'), findsOneWidget);
      }
    }
  });

  test('image validation checks real PNG, oversized dimensions and malformed JPEG segments', () async {
    // A 2 × 2 RGB PNG keeps the decoder test independent of the host filesystem.
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAC0lEQVR4nGNgQAYAAA4AAamRc7EAAAAASUVORK5CYII=',
    );
    expect(validImageHeader(bytes), isTrue);
    await validatePolicyImage(bytes);
    ByteData.sublistView(bytes).setUint32(16, 16000001);
    expect(validImageHeader(bytes), isFalse);
    final jpeg = Uint8List(24)
      ..setAll(0, [
        255,
        216,
        255,
        224,
        0,
        4,
        0,
        0,
        255,
        194,
        0,
        11,
        8,
        0,
        64,
        0,
        64,
      ]);
    expect(validImageHeader(jpeg), isTrue);
    jpeg[5] = 255;
    expect(validImageHeader(jpeg), isFalse);
    expect(validImageHeader(Uint8List(0)), isFalse);
  });
}
