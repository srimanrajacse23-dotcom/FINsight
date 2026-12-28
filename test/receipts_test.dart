import 'dart:convert';

import 'package:finsight/auth/api_client.dart';
import 'package:finsight/features/personal/receipts.dart';
import 'package:finsight/finance/data/demo_repository.dart';
import 'package:finsight/finance/data/receipt_repository.dart';
import 'package:finsight/finance/state/finance.dart';
import 'package:finsight/finance/state/receipts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late DemoRepository ledger;
  late List<Json> checks;
  late RemoteReceiptRepository repo;

  setUp(() async {
    ledger = DemoRepository(DateTime.now());
    checks = [];
    final api = ApiClient(
      'https://example.test',
      client: MockClient((r) async {
        final Json response = switch (r.url.pathSegments.last) {
          'login' => {
            'access': 'test',
            'user': {'id': 'demo'},
          },
          'extract' => {
            'merchant': 'Forest Cafe',
            'amount': 25200,
            'day': '2025-05-22',
            'category': 'Food & Dining',
            'reason': 'Matched a spending keyword',
          },
          'suggest' => {'category': 'Shopping'},
          'check' => {'duplicate': true},
          'review' => {
            'items': [
              {
                'id': 'TXN1',
                'description': 'Grocery Store',
                'amount': 124050,
                'category': 'Shopping',
                'day': '2025-05-22',
                'duplicate': true,
              },
            ],
            'more': false,
          },
          _ => throw StateError('Unexpected route'),
        };
        if (r.url.path.endsWith('/check')) checks.add(jsonDecode(r.body));
        return http.Response(jsonEncode(response), 200);
      }),
    );
    addTearDown(api.close);
    await api.login('test@example.test', 'test');
    repo = RemoteReceiptRepository(api);
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          financeRepositoryProvider.overrideWithValue(ledger),
          receiptProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: ReceiptScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Receipt review requires explicit save and rechecks edited fields',
    (tester) async {
      final before = (await ledger.snapshot()).totalBalance.minor;
      await pump(tester);
      await tap(tester, 'Review expense');
      expect(
        find.text('Choose an image or paste the receipt text.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byType(TextField).first,
        'Forest Cafe\nTotal INR 252.00',
      );
      await tap(tester, 'Review expense');
      expect(find.text('Review receipt'), findsOneWidget);
      expect(find.text('252.00'), findsOneWidget);
      await tap(tester, 'Cancel');
      expect(checks, isEmpty);
      expect((await ledger.snapshot()).totalBalance.minor, before);
      await tap(tester, 'Review expense');
      await tester.enterText(find.byType(TextFormField).at(0), '253.05');
      await tester.enterText(find.byType(TextFormField).at(2), 'Forest Mart');
      await tap(tester, 'Suggest category');
      await tap(tester, 'Save transaction');
      expect(find.text('Possible duplicate'), findsOneWidget);
      expect(checks.single['amount'], 25305);
      expect(checks.single['merchant'], 'Forest Mart');
      expect(
        DateTime.parse(checks.single['date']).toLocal(),
        DateTime(2025, 5, 22),
      );
      await tap(tester, 'Go back');
      expect((await ledger.snapshot()).totalBalance.minor, before);
      await tap(tester, 'Save transaction');
      await tap(tester, 'Record another');
      final after = await ledger.snapshot();
      expect(after.totalBalance.minor, before - 25305);
      final row = after.history.singleWhere((t) => t.merchant == 'Forest Mart');
      expect(row.category, 'Shopping');
      expect(find.text('Review receipt'), findsNothing);
    },
  );

  testWidgets('Review inbox opens editable transaction details', (
    tester,
  ) async {
    await pump(tester);
    expect(find.textContaining('Possible duplicate'), findsOneWidget);
    await tap(tester, 'Grocery Store · ₹1,240.50');
    expect(find.text('Transaction details'), findsOneWidget);
    await tap(tester, 'Edit');
    await tester.enterText(find.byType(TextFormField).at(1), 'Reviewed shop');
    await tap(tester, 'Save changes');
    expect((await ledger.transaction('TXN1')).title, 'Reviewed shop');
    expect(checks, isEmpty);
  });
}
