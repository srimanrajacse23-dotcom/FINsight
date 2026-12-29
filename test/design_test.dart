import 'package:finsight/shared/navigation/mobile_controls.dart';
import 'package:finsight/features/dashboard/work_trend.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/shared/widgets/fin_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/finsight_test_utils.dart';

void main() {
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
