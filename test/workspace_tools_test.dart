import 'package:finsight/shared/widgets/workspace_tools.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Workspace actions form a row or stack with larger text', (
    t,
  ) async {
    int taps = 0;
    Future<void> show(double scale) => t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: SingleChildScrollView(
              child: SizedBox(
                width: 540,
                child: WorkspaceTools([
                  for (final label in [
                    'Virtual gold',
                    'Net worth',
                    'Loan planner',
                  ])
                    (
                      label,
                      Icons.wallet,
                      () {
                        taps++;
                      },
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
    await show(1);
    final gold = find.text('Virtual gold'), loan = find.text('Loan planner');
    expect(t.getCenter(gold).dy, t.getCenter(loan).dy);
    await show(2);
    await t.pumpAndSettle();
    expect(t.getCenter(gold).dy, lessThan(t.getCenter(loan).dy));
    await t.tap(loan);
    expect(taps, 1);
    expect(t.takeException(), isNull);
  });
  testWidgets('Loading and retry states fit compact viewports', (t) async {
    int attempts = 0;
    Widget content(VoidCallback? retry) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 130,
          width: 240,
          child: WorkspaceStatus('business books', retry: retry),
        ),
      ),
    );
    await t.pumpWidget(content(null));
    expect(find.text('Loading business books…'), findsOneWidget);
    await t.pumpWidget(content(() => attempts++));
    expect(attempts, 0);
    await t.ensureVisible(find.text('Try again'));
    await t.tap(find.text('Try again'));
    expect(attempts, 1);
    expect(t.takeException(), isNull);
  });
}
