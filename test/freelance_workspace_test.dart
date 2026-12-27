import 'package:finsight/features/studio/workspace.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/domain/studio.dart';
import 'package:finsight/finance/state/studio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Freelancer mobile dashboard links the client, project and timesheet',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final book = StudioBook({
        'today': '2026-12-28',
        'months': [9000, 10000, 5000, 7000, 0, 0, 0],
        'people': {
          'studio': {'id': 'studio', 'name': 'Sample Studio'},
        },
        'items': {
          'design': {
            'id': 'design',
            'name': 'Website',
            'party': 'studio',
            'hours': 8,
            'minutes': 45,
            'unbilled': 45,
            'amount': 50000,
            'available': 41000,
            'paid': 9000,
            'due': '2027-01-10',
          },
        },
        'times': {
          'review': {
            'id': 'review',
            'parent': 'design',
            'minutes': 45,
            'day': '2026-12-28',
            'name': 'Review',
            'billable': true,
          },
        },
        'history': [],
        'tasks': {},
        'docs': {},
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            studioProvider(ProfileType.freelancer)
                .overrideWith((ref) async => book),
          ],
          child: const MaterialApp(
            home: StudioWorkspace(ProfileType.freelancer),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('This month'), findsOneWidget);
      await tester.tap(find.text('Clients'));
      await tester.pumpAndSettle();
      expect(find.text('Sample Studio'), findsOneWidget);
      await tester.tap(find.textContaining('Website ·'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Available to invoice'), findsOneWidget);
      await tester.tap(find.text('Time'));
      await tester.pumpAndSettle();
      expect(find.text('Weekly timesheets'), findsOneWidget);
      expect(find.textContaining('Billable · 0h 45m'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
