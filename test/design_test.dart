import 'package:finsight/features/personal/widgets/budget_progress_card.dart';
import 'package:finsight/finance/domain/ledger.dart';
import 'package:finsight/finance/domain/money.dart';
import 'package:finsight/app/theme/app_theme.dart';
import 'package:finsight/shared/widgets/fin_feedback.dart';
import 'package:finsight/shared/navigation/mobile_controls.dart';
import 'package:finsight/features/dashboard/work_trend.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/shared/widgets/fin_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/finsight_test_utils.dart';

void main() {
  testWidgets(
    'Large budgets stay readable at phone width and double text size',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: SingleChildScrollView(
                child: SizedBox(
                  width: 280,
                  child: BudgetProgressCard(
                    budget: BudgetData(
                      MonetaryAmount(999999999999),
                      MonetaryAmount(123456789012),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Budget semantics match over-limit and near-limit figures', (
    tester,
  ) async {
    for (final (spent, expected) in [(10300, '103%'), (9999, '99%')]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BudgetProgressCard(
              budget: BudgetData(MonetaryAmount(10000), MonetaryAmount(spent)),
            ),
          ),
        ),
      );
      expect(find.text('$expected used'), findsOneWidget);
      final node = tester.getSemantics(find.byType(FinMeter));
      expect(node.value, expected);
      expect(node.label, 'Monthly budget');
    }
  });

  testWidgets('iOS detail pages retain interactive edge navigation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: Text('Overview')),
      ),
    );
    Navigator.of(tester.element(find.text('Overview'))).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(appBar: AppBar(title: const Text('Details'))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Details'), findsOneWidget);
    await tester.dragFrom(const Offset(2, 250), const Offset(680, 0));
    await tester.pumpAndSettle();
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Details'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets(
    'Animated meter announces the final value immediately and respects reduced motion',
    (tester) async {
      Widget host(double ratio, bool reduced) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Scaffold(
            body: FinMeter(value: ratio, semanticsLabel: 'Budget'),
          ),
        ),
      );
      await tester.pumpWidget(host(.8, false));
      LinearProgressIndicator meter() =>
          tester.widget(find.byType(LinearProgressIndicator));
      expect(meter().semanticsValue, '80%');
      await tester.pump(const Duration(milliseconds: 90));
      expect(meter().value, inExclusiveRange(0, .8));
      await tester.pumpWidget(host(.5, true));
      expect(meter().value, .5);
      expect(meter().semanticsLabel, 'Budget');
    },
  );
  testWidgets(
    'Large text keeps exact workspace totals visible on a narrow screen',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(2)),
              child: const SizedBox(
                width: 280,
                child: FinMetric('Outstanding invoices', '₹12,34,567.89'),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getTopLeft(find.text('₹12,34,567.89')).dy,
        greaterThan(tester.getTopLeft(find.text('Outstanding invoices')).dy),
      );
    },
  );

  testWidgets('iOS uses drag dismissal and leaves the home indicator clear', (
    tester,
  ) async {
    tester.view.padding = FakeViewPadding(bottom: 34, top: 47);
    await pumpFinSight(tester, initialLocation: '/dashboard/personal/home');
    final bar = find.byType(NavigationBar);
    final context = tester.element(bar);
    expect(
      ScrollConfiguration.of(context).getKeyboardDismissBehavior(context),
      ScrollViewKeyboardDismissBehavior.onDrag,
    );
    expect(
      tester.getBottomLeft(bar).dy,
      lessThanOrEqualTo(TestSizes.mobile.height - 34),
    );
    expect(tester.getSize(bar).height, greaterThanOrEqualTo(44));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Profile sheet supports cancellation and explicit selection', (
    tester,
  ) async {
    ProfileType? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                selected = await chooseWorkspace(context, ProfileType.personal);
              },
              child: const Text('Choose'),
            ),
          ),
        ),
      ),
    );
    for (final label in ['Cancel', 'Merchant']) {
      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(selected, label == 'Cancel' ? null : ProfileType.merchant);
    }
  });

  testWidgets(
    'Review both directions of cash flow without leaving the dashboard',
    (tester) async {
      var reports = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkTrend(
              const [
                (month: '2026-03', incoming: 10000, outgoing: 2500, net: 7500),
                (month: '2026-02', incoming: 5000, outgoing: 6000, net: -1000),
              ],
              ProfileType.merchant,
              () => reports = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Mar 2026'), findsOneWidget);
      await tester.tap(find.text('Feb'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Feb 2026'), findsOneWidget);
      expect(find.textContaining('₹60.00'), findsOneWidget);
      expect(reports, isFalse);
      await tester.tap(find.byTooltip('Open reports'));
      expect(reports, isTrue);
    },
  );
  testWidgets(
    'Reduced motion finishes immediately and a destination change retains input',
    (tester) async {
      Widget host(bool off, int tab) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: off),
          child: Scaffold(
            body: FinReveal(destination: tab, child: const TextField()),
          ),
        ),
      );
      await tester.pumpWidget(host(false, 0));
      final fade = find
          .descendant(
            of: find.byType(FinReveal),
            matching: find.byType(Opacity),
          )
          .first;
      expect(tester.widget<Opacity>(fade).opacity, lessThan(1));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Draft');
      await tester.pumpWidget(host(true, 1));
      expect(tester.widget<Opacity>(fade).opacity, 1);
      expect(find.text('Draft'), findsOneWidget);
      await tester.pumpWidget(host(true, 2));
      expect(tester.widget<Opacity>(fade).opacity, 1);
    },
  );
}
