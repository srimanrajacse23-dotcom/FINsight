import 'package:finsight/features/insights/centre.dart';
import 'package:finsight/finance/data/centre_repository.dart';
import 'package:finsight/finance/domain/centre.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/state/centre.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository extends Fake implements CentreRepository {
  int comparisons = 0;
  bool read = false;
  ProfileReport report(ProfileType p) => (
    profile: p,
    months: [(month: '2026-10', incoming: 102, outgoing: 1, net: 101)],
    forecastIncome: null,
    forecastExpenses: null,
  );
  @override
  Future<CentreOverview> overview(ProfileType profile) async {
    expect(profile, ProfileType.business);
    final item = (
      id: 'one',
      day: '2026-10-01',
      title: 'Sample bill',
      detail: 'Due soon',
      kind: 'bill',
      amount: 1,
      read: read,
    );
    return (
      today: '2026-10-01',
      calendar: [item],
      alerts: [item],
      report: report(profile),
      coach: <Answer>[],
    );
  }

  @override
  Future<void> markRead(ProfileType profile, String id) async {
    expect((profile, id), (ProfileType.business, 'one'));
    read = true;
  }

  @override
  Future<List<ProfileReport>> compare() async {
    comparisons++;
    return ProfileType.values.map(report).toList();
  }
}

void main() {
  testWidgets(
    'Profile alerts persist and comparison requires an explicit choice',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(350, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = _Repository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [centreRepository.overrideWithValue(repo)],
          child: const MaterialApp(home: MoneyCentre(ProfileType.business)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sample bill'), findsOneWidget);
      Future<void> tap(String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap('Alerts');
      await tap('Mark as read');
      expect(repo.read, isTrue);
      expect(find.text('Sample bill'), findsNothing);
      await tap('Reports');
      expect(repo.comparisons, 0);
      expect(find.textContaining('Merchant ·'), findsNothing);
      await tap('Compare all four of my profiles');
      expect(repo.comparisons, 1);
      expect(find.textContaining('Merchant ·'), findsOneWidget);
      await tap('Show only Business');
      expect(find.textContaining('Merchant ·'), findsNothing);
    },
  );
}
