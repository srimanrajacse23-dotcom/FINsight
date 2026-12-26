import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../finance/domain/insights.dart';
import '../../finance/domain/money.dart';
import '../../shared/widgets/financial_view.dart';
import '../../shared/widgets/finsight_section_card.dart';

class CoachScreen extends StatefulWidget {
  const CoachScreen({super.key});
  @override
  State<CoachScreen> createState() => _CoachState();
}

class _CoachState extends State<CoachScreen> {
  final input = TextEditingController();
  final history = <(String, String)>[];
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void ask(GuidanceService service, String value) {
    if (value.trim().isEmpty) return;
    setState(() {
      history.insert(0, (value.trim(), service.answer(value)));
      input.clear();
    });
  }

  @override
  Widget build(BuildContext context) => FinancialView(
    builder: (data, demo) {
      final service = Insights(data);
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                const Text('Financial coach', style: AppTypography.headline),
                const Text(
                  'Rule-based answers from this demo ledger. No AI model is running.',
                ),
                FinsightSectionCard(
                  title: 'This month',
                  color: AppColors.mint,
                  child: Text(
                    '${service.top}\n${service.savings}\n${service.budget}',
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final q in const [
                      'How much did I spend this month?',
                      'Which category costs me the most?',
                      'Can I afford ₹10,000?',
                      'How much budget remains?',
                      'What bills are upcoming?',
                      'How much did I save?',
                      'Spending forecast',
                    ])
                      ActionChip(
                        label: Text(q, maxLines: 3),
                        onPressed: () => ask(service, q),
                      ),
                  ],
                ),
                TextField(
                  controller: input,
                  maxLength: 200,
                  onSubmitted: (v) => ask(service, v),
                  decoration: InputDecoration(
                    labelText: 'Ask about your finances',
                    counterText: '',
                    suffixIcon: IconButton(
                      tooltip: 'Ask',
                      icon: const Icon(Icons.send_rounded),
                      onPressed: () => ask(service, input.text),
                    ),
                  ),
                ),
                if (history.isNotEmpty) ...[
                  const Text(
                    'Session answers · newest first, as of each question',
                    style: AppTypography.caption,
                  ),
                  for (final (question, answer) in history)
                    Semantics(
                      liveRegion: true,
                      child: FinsightSectionCard(
                        title: question,
                        child: Text(answer),
                      ),
                    ),
                ],
                FinsightSectionCard(
                  title: 'Spending by category',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      if (service.categories.isEmpty)
                        const Text('No expenses this month.'),
                      for (final c in service.categories)
                        Text('${c.key} · ${formatRupees(c.value)}'),
                      TextButton(
                        onPressed: () => context.go(
                          AppRoutes.profileTab('personal', AppRoutes.tabTrack),
                        ),
                        child: const Text('Inspect transactions'),
                      ),
                    ],
                  ),
                ),
                FinsightSectionCard(
                  title: 'Things to review',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      for (final insight in service.insights) Text(insight),
                      TextButton(
                        onPressed: () => context.go(
                          AppRoutes.profileTab('personal', AppRoutes.tabPlan),
                        ),
                        child: const Text('Open Plan'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
