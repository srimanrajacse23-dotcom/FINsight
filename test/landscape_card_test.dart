import 'package:finsight/features/dashboard/work_trend.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/domain/work.dart';
import 'package:finsight/shared/widgets/landscape_card.dart';
import 'package:finsight/shared/widgets/fin_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final p in ProfileType.values) {
    testWidgets('Landscape responds without moving controls · ${p.name}', (
      tester,
    ) async {
      int taps = 0;
      Widget host(bool off) => MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(disableAnimations: off),
            child: SizedBox(
              width: 320,
              height: 230,
              child: LandscapeCard(
                p,
                child: Center(
                  child: TextButton(
                    onPressed: () => taps++,
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(host(false));
      final target = find.text('Open');
      final start = tester.getCenter(target);
      await tester.pump(const Duration(milliseconds: 240));
      final gesture = await tester.startGesture(const Offset(250, 90));
      await gesture.moveTo(const Offset(210, 95));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getCenter(target), start);
      await gesture.up();
      await tester.pumpAndSettle();
      await tester.tap(target);
      expect(taps, 1);
      await tester.pumpWidget(host(true));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(25, 20));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }
  testWidgets('Work cards fit a compact screen with enlarged values', (
    t,
  ) async {
    for (final p in ProfileType.values.skip(1)) {
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                textScaler: TextScaler.linear(1.6),
                disableAnimations: true,
              ),
              child: SingleChildScrollView(
                child: SizedBox(
                  width: 280,
                  child: ActionEntrance(
                    2,
                    child: WorkBalance(
                      WorkBook(
                        profile: p,
                        today: '2026-05-13',
                        daily: 0,
                        entries: const [],
                        months: const [
                          (
                            month: '2026-05',
                            incoming: 4500000000,
                            outgoing: 1200000000,
                            net: 3300000000,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('Trends'), findsOneWidget);
    }
  });
}
