import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../finance/domain/insights.dart';
import '../../shared/widgets/dashboard_design.dart';
import '../../shared/widgets/financial_view.dart';
import '../../shared/widgets/finsight_section_card.dart';

import 'widgets/category_chart.dart';
import 'widgets/coach_art.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/session.dart';
import '../../finance/state/intelligence.dart';

class CoachScreen extends ConsumerStatefulWidget {
  const CoachScreen({super.key});
  @override
  ConsumerState<CoachScreen> createState() => _CoachState();
}

class _CoachState extends ConsumerState<CoachScreen> {
  final answerKey = GlobalKey();
  final input = TextEditingController();
  final history = <(String, String)>[];
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  bool busy = false;
  String? error;
  Future<void> ask(GuidanceService service, String value) async {
    if (busy) return;
    if (value.trim().isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    String response;
    try {
      response = backendMode
          ? await ref.read(intelligenceProvider).ask(value.trim())
          : service.answer(value);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Could not get an answer. Try again.';
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      history.insert(0, (value.trim(), response));
      input.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = answerKey.currentContext;
        if (target != null) Scrollable.ensureVisible(target, alignment: .2);
      });
    });
  }

  @override
  Widget build(BuildContext context) => FinancialView(
    builder: (data, demo) {
      final service = Insights(data, includeDemoForecast: demo);
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                BrandHeader(service.insights),
                const Text('Financial Coach', style: AppTypography.headline),
                const DashboardBanner(
                  'Hello there!',
                  'How can I help with your finances today?',
                  art: CustomPaint(size: Size(108, 108), painter: CoachArt()),
                ),
                ActionTiles([
                  (
                    Icons.bar_chart_rounded,
                    'Analyse spending',
                    () => ask(service, 'Which category costs me the most?'),
                  ),
                  (
                    Icons.shopping_cart_outlined,
                    'Test a purchase',
                    () => context.go(
                      AppRoutes.profileTab('personal', AppRoutes.tabPlan),
                    ),
                  ),
                  (
                    Icons.account_balance_wallet_outlined,
                    'Budget left',
                    () => ask(service, 'How much budget remains?'),
                  ),
                  (
                    Icons.savings_outlined,
                    'Check savings',
                    () => ask(service, 'How much did I save?'),
                  ),
                ]),
                if (busy) const LinearProgressIndicator(),
                if (error != null) Text(error!),
                if (history.isNotEmpty)
                  Semantics(
                    key: answerKey,
                    liveRegion: true,
                    child: FinsightSectionCard(
                      title: history.first.$1,
                      child: Text(history.first.$2),
                    ),
                  ),
                FinsightSectionCard(
                  title: 'This month’s insight',
                  trailing: const Icon(
                    Icons.auto_awesome,
                    color: AppColors.gold,
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.mint,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '${service.top} ${service.savings} ${service.budget}',
                      style: const TextStyle(height: 1.45),
                    ),
                  ),
                ),
                FinsightSectionCard(
                  title: 'Ask FINsight',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Text(
                        demo
                            ? 'Rule-based answers from the demo ledger.'
                            : 'Rule-based answers from your ledger.',
                        style: AppTypography.caption,
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final q in const [
                            'How much did I spend this month?',
                            'Can I afford ₹10,000?',
                            'What bills are upcoming?',
                            'Spending forecast',
                            if (backendMode) ...[
                              'How much can I safely save?',
                              'Which category is increasing?',
                              'What changed last month?',
                              'How can I improve my health score?',
                              'Any unusual patterns?',
                            ],
                          ])
                            ActionChip(
                              label: Text(q, maxLines: 4),
                              shape: const StadiumBorder(),
                              onPressed: () => ask(service, q),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                TextField(
                  controller: input,
                  enabled: !busy,
                  maxLength: 200,
                  onSubmitted: (v) => ask(service, v),
                  decoration: InputDecoration(
                    labelText: 'Ask about your finances',
                    counterText: '',
                    prefixIcon: const Icon(
                      Icons.auto_awesome,
                      color: AppColors.forestMid,
                    ),
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(32)),
                    ),
                    suffixIcon: IconButton.filled(
                      tooltip: 'Ask',
                      icon: const Icon(Icons.send_rounded),
                      onPressed: () => ask(service, input.text),
                    ),
                  ),
                ),
                if (history.length > 1) ...[
                  const Text(
                    'Earlier answers · newest first, as of each question',
                    style: AppTypography.caption,
                  ),
                  for (final (question, answer) in history.skip(1))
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
                      CategoryChart(service.categories),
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
