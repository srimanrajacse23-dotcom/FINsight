import '../insights/conversation.dart';
import '../../shared/widgets/groq_consent.dart';
import '../../shared/widgets/dictation.dart';
import '../../finance/domain/profile.dart';
import '../insights/centre.dart';
import 'widgets/spending_details.dart';
import 'reports.dart';
import 'report_history.dart';
import '../../finance/data/intelligence.dart';

import '../../finance/state/wallet.dart' show phoneDemo;

import 'package:flutter/material.dart';

import '../../app/android_tools.dart';
import '../insights/notebook.dart';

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
  bool remember = false;
  @override
  void initState() {
    super.initState();
    if (backendMode) {
      history.addAll(ref.read(personalHistory));
      remember = history.isNotEmpty;
    }
  }

  void cache() {
    if (backendMode) {
      ref.read(personalHistory)
        ..clear()
        ..addAll(remember ? history : []);
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  bool local = phoneDemo;
  bool groq = false;
  String? previous, followUp;
  Evidence? evidence;
  bool busy = false;
  String? error;
  Future<void> ask(GuidanceService service, String value) async {
    if (busy) return;
    if (value.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    String response;
    try {
      if (backendMode) {
        final result = await ref
            .read(intelligenceProvider)
            .askLocal(value.trim(), previous, local: local, groq: groq);
        response = result.answer;
        evidence = result.evidence;
        previous = result.topic;
        followUp = result.followUp;
      } else {
        response = service.answer(value);
      }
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
      if (history.length > 10) {
        history.removeLast();
      }
      cache();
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
                BrandHeader(
                  service.insights,
                  hasReviews: hasReviews(data),
                  onReview: () => reviewAlerts(context, data),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Financial Coach',
                        style: AppTypography.headline.onSurface(context),
                      ),
                    ),
                    if (history.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear conversation',
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                history.clear();
                                cache();
                                previous = null;
                                evidence = null;
                                followUp = null;
                                input.clear();
                              }),
                        icon: const Icon(Icons.clear_all),
                      ),
                  ],
                ),
                if (backendMode)
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('Explain my spending and savings limits'),
                    onPressed: () => openCentre(
                      context,
                      ProfileType.personal,
                      CentrePage.coach,
                    ),
                  ),
                if (backendMode)
                  SwitchListTile(
                    title: const Text(
                      phoneDemo ? 'Hybrid AI Coach' : 'Local AI · Ollama',
                    ),
                    subtitle: const Text(
                      phoneDemo
                          ? 'FLAN-T5 helps select tips. Your figures are calculated fresh. Avoid private details.'
                          : 'For this session, share your question with digits masked, the last topic and summary labels with Ollama on the server. Avoid personal details.',
                    ),
                    value: local,
                    onChanged: busy
                        ? null
                        : (v) => setState(() {
                            local = v;
                            if (!v) groq = false;
                            previous = null;
                            followUp = null;
                          }),
                  ),
                if (backendMode && phoneDemo)
                  const OpenConversation(ProfileType.personal),
                if (backendMode && phoneDemo && local)
                  GroqConsent(
                    enabled: groq,
                    onChanged: busy ? null : (v) => setState(() => groq = v),
                  ),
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
                if (busy) ...[
                  const LinearProgressIndicator(),
                  const Text('Coach is checking your records…'),
                ],
                if (phoneDemo && androidTools)
                  CoachNotebook(
                    ProfileType.personal,
                    history.firstOrNull?.$1,
                    history.firstOrNull?.$2,
                  ),
                if (error != null) Text(error!),
                if (history.isNotEmpty)
                  Semantics(
                    key: answerKey,
                    liveRegion: true,
                    child: FinsightSectionCard(
                      title: history.first.$1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(history.first.$2),
                          if (!demo) ...[
                            const Divider(),
                            if (evidence case final record?)
                              OutlinedButton.icon(
                                icon: const Icon(Icons.receipt_long),
                                label: const Text('View records'),
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => _EvidenceRecords(record),
                                  ),
                                ),
                              )
                            else ...[
                              const Text(
                                'Forecasts are estimates. Health scores are illustrative.',
                              ),
                              Wrap(
                                spacing: 8,
                                children: [
                                  TextButton(
                                    onPressed: () =>
                                        spendingDetails(context, data),
                                    child: const Text(
                                      'Safe to spend calculation',
                                    ),
                                  ),
                                  const ReportLink(),
                                ],
                              ),
                            ],
                          ],
                          if (local &&
                              previous != null &&
                              previous != 'unknown')
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final prompt in [
                                  'Break it down',
                                  'What should I do next?',
                                ])
                                  ActionChip(
                                    label: Text(prompt),
                                    onPressed: busy
                                        ? null
                                        : () => ask(service, prompt),
                                  ),
                              ],
                            ),
                          if (followUp != null)
                            TextButton.icon(
                              onPressed: busy
                                  ? null
                                  : () => ask(service, followUp!),
                              icon: const Icon(Icons.subdirectory_arrow_right),
                              label: Text(followUp!),
                            ),
                        ],
                      ),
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
                            : local
                            ? phoneDemo
                                  ? 'Your ledger supplies every figure. Direct lookups skip AI. Check the source below each reply.'
                                  : 'Ollama interprets questions. Your ledger supplies the figures.'
                            : 'Rule-based answers from your ledger.',
                        style: AppTypography.caption.onSurface(context),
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
                              'What is my daily allowance?',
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
                Align(
                  alignment: Alignment.centerRight,
                  child: Dictation(input, 200),
                ),
                TextField(
                  key: const ValueKey('coach-question'),
                  controller: input,
                  readOnly: busy,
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
                if (backendMode)
                  SwitchListTile(
                    value: remember,
                    title: const Text('Remember chat in this session'),
                    subtitle: const Text(
                      'Keep the last ten answers until sign out. Answers reflect the time you asked.',
                    ),
                    onChanged: (v) => setState(() {
                      remember = v;
                      cache();
                    }),
                  ),
                if (history.length > 1) ...[
                  Text(
                    'Earlier answers · newest first, as of each question',
                    style: AppTypography.caption.onSurface(context),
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

class _EvidenceRecords extends ConsumerWidget {
  const _EvidenceRecords(this.evidence);
  final Evidence evidence;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = reportProvider(
      'custom&start=${evidence.start}&end=${evidence.end}',
    );
    final state = ref.watch(provider);
    return state.when(
      data: (report) =>
          ReportHistory(report: report, initialCategory: evidence.category),
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => Scaffold(
        appBar: AppBar(),
        body: Center(
          child: TextButton(
            onPressed: () => ref.invalidate(provider),
            child: const Text('Could not load records. Retry'),
          ),
        ),
      ),
    );
  }
}
