import 'package:finsight/features/insights/work_coach.dart';
import 'package:finsight/finance/data/work_coach.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/domain/work_coach.dart';
import 'package:finsight/finance/state/work_coach.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const advice = (
  month: '2026-11',
  income: 12000,
  expenses: 4500,
  health: 'Review',
  forecast: 'Limited',
  topic: 'income',
  source: 'Calculated',
  reply: 'Recorded receipts',
);

class FakeCoach extends Fake implements WorkCoachRepository {
  final prompts = <(String, String?, bool)>[];
  @override
  Future<WorkAdvice> ask(
    ProfileType p,
    String text,
    String? previous,
    bool local, [
    String? model,
    bool groq = false,
  ]) async {
    prompts.add((text, previous, local));
    return advice;
  }
}

void main() {
  test('Scenario uses paise and leaves the ledger unchanged', () {
    expect(scenarioNet(advice, '10.01', '25.75'), 5926);
    expect(scenarioNet(advice, '0', '100'), -2500);
    expect(() => scenarioNet(advice, '0', '0.009'), throwsArgumentError);
  });
  testWidgets(
    'Coach preserves context only until cleared and defaults to offline rules',
    (t) async {
      await t.binding.setSurfaceSize(const Size(360, 760));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final fake = FakeCoach();
      await t.pumpWidget(
        ProviderScope(
          overrides: [workCoachRepository.overrideWithValue(fake)],
          child: const MaterialApp(home: WorkCoach(ProfileType.merchant)),
        ),
      );
      await t.pumpAndSettle();
      for (final text in ['Income', 'Tell me more', 'Clear conversation']) {
        await t.ensureVisible(find.text(text));
        await t.pumpAndSettle();
        await t.tap(find.text(text));
        await t.pumpAndSettle();
      }
      expect(fake.prompts.last, ('Tell me more', 'income', false));
      expect(find.text('Recorded receipts'), findsNothing);
    },
  );
}
