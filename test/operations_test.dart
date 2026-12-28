import 'package:finsight/finance/domain/operations.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/data/operations_repository.dart';
import 'package:finsight/finance/state/operations.dart';
import 'package:finsight/features/dashboard/operations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeOffice extends Fake implements OperationsRepository {
  int count = 0;
  @override
  Future<Office> load() async => (
    today: '2026-01-01',
    version: 'one',
    cards: <WorkCard>[
      (
        section: 'Approvals',
        title: 'Design',
        lines: ['INR 100'],
        parent: 'a',
        actions: <Operation>[
          (kind: 'approve', title: 'Approve', fields: <InputSpec>[]),
        ],
      ),
    ],
  );
  @override
  Future<void> submit(
    String id,
    String version,
    String kind,
    String? parent,
    Map<String, String> values,
  ) async {
    expect([version, kind, parent], ['one', 'approve', 'a']);
    count++;
  }
}

void main() {
  test('Encode money and percentage without rounding', () {
    String encode(String type, String s) =>
        encodeInput((key: 'x', label: 'X', type: type), s);
    expect(encode('money', '20.05'), '2005');
    expect(encode('percent', '5.25'), '525');
    for (final s in ['100.01', '0.001', '-1']) {
      expect(() => encode('percent', s), throwsA(anything));
    }
  });
  testWidgets('Review and cancel before confirming a payable once', (t) async {
    await t.binding.setSurfaceSize(const Size(340, 700));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final repo = FakeOffice();
    const p = ProfileType.business;
    await t.pumpWidget(
      ProviderScope(
        overrides: [operationsRepository(p).overrideWithValue(repo)],
        child: const MaterialApp(home: OfficeScreen(p)),
      ),
    );
    await t.pumpAndSettle();
    for (final choice in ['Cancel', 'Confirm']) {
      await t.tap(find.text('Approve'));
      await t.pumpAndSettle();
      expect(find.textContaining('overhead payable'), findsOneWidget);
      expect(repo.count, 0);
      await t.tap(find.text(choice));
      await t.pumpAndSettle();
    }
    expect(repo.count, 1);
  });
}
