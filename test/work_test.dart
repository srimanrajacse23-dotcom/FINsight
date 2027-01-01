import 'package:finsight/features/dashboard/work_screen.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/domain/work.dart';
import 'package:finsight/finance/state/work.dart';
import 'package:finsight/shared/navigation/dashboard_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

WorkBook fixture(ProfileType p) => WorkBook(
  profile: p,
  today: '2026-04-06',
  daily: 900,
  target: 2000,
  months: [
    (month: '2026-04', incoming: 1000, outgoing: 100, net: 900),
    for (var i = 0; i < 5; i++)
      (month: 'Prior $i', incoming: i * 100, outgoing: 0, net: i * 100),
  ],
  entries: [
    (
      id: 'one',
      label: '${p.title} record',
      day: '2026-04-02',
      kind: p.credit.toLowerCase(),
      amount: 1000,
      remaining: p == ProfileType.merchant ? 900 : null,
      sale: null,
    ),
  ],
);

void main() {
  testWidgets('work controls have accessible labels and Android targets', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workProvider.overrideWith((ref, p) async => fixture(p))],
        child: const MaterialApp(
          home: Scaffold(
            body: WorkScreen(
              profile: ProfileType.business,
              tab: DashboardTab.home,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    semantics.dispose();
  });

  for (final p in ProfileType.values.skip(1)) {
    for (final tab in DashboardTab.values) {
      testWidgets('${p.title} ${tab.label} reads only its own records', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(const Size(320, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              workProvider.overrideWith((ref, profile) async {
                expect(profile, p);
                return fixture(profile);
              }),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: WorkScreen(profile: p, tab: tab),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('₹9.00'), findsWidgets);
        switch (tab) {
          case DashboardTab.home:
            expect(find.text(p.focus), findsOneWidget);
          case DashboardTab.pay:
            await tester.tap(find.text('Record ${p.credit.toLowerCase()}'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Save'));
            await tester.pumpAndSettle();
            expect(find.textContaining('positive INR'), findsOneWidget);
          case DashboardTab.track:
            expect(find.text('Six-month history'), findsOneWidget);
          case DashboardTab.plan:
            final target = find.text('Set monthly target');
            await tester.scrollUntilVisible(
              target,
              180,
              scrollable: find.byType(Scrollable).first,
            );
            expect(target, findsOneWidget);
            await tester.tap(target);
            await tester.pumpAndSettle();
            expect(find.text('Monthly target'), findsOneWidget);
          case DashboardTab.coach:
            expect(find.text(fixture(p).evidence), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
  test('client income and net targets reflect distinct goals', () {
    expect(fixture(ProfileType.freelancer).progress, 1000);
    expect(fixture(ProfileType.merchant).progress, 900);
    expect(fixture(ProfileType.business).progress, 900);
    expect(fixture(ProfileType.freelancer).evidence, contains('income · 1'));
  });
}
