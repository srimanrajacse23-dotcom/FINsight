import 'conversation.dart';
import '../../shared/widgets/groq_consent.dart';
import '../../shared/widgets/dashboard_design.dart';

import '../../finance/state/wallet.dart' show phoneDemo;

import 'package:flutter/material.dart';

import '../../app/android_tools.dart';
import '../insights/notebook.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/widgets/dictation.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/work.dart';
import '../../finance/domain/work_coach.dart';
import '../../finance/state/work_coach.dart';
import '../../shared/widgets/finsight_section_card.dart';

class WorkCoach extends ConsumerStatefulWidget {
  const WorkCoach(this.profile, {super.key});
  final ProfileType profile;
  @override
  ConsumerState<WorkCoach> createState() => _CoachState();
}

class _CoachState extends ConsumerState<WorkCoach> {
  final question = TextEditingController();
  final incoming = TextEditingController(text: '0');
  final outgoing = TextEditingController(text: '0');
  final history = <(String, WorkAdvice)>[];
  bool busy = false, local = phoneDemo, failed = false;
  bool groq = false;
  String? model;
  int latency = 0;
  bool remember = false;
  WorkAdvice? data;
  @override
  void initState() {
    super.initState();
    final saved = ref.read(chatProvider(widget.profile));
    remember = saved.isNotEmpty;
    history.addAll(saved);
    ask('');
  }

  @override
  void dispose() {
    question.dispose();
    incoming.dispose();
    outgoing.dispose();
    super.dispose();
  }

  Future<void> ask(String text) async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final timer = Stopwatch()..start();
      final result = await ref
          .read(workCoachRepository)
          .ask(
            widget.profile,
            text,
            history.firstOrNull?.$2.topic,
            local,
            model,
            groq,
          );
      if (!mounted) return;
      setState(() {
        latency = timer.elapsedMilliseconds;
        data = result;
        if (text.isNotEmpty) {
          history.insert(0, (text, result));
          if (history.length > 10) history.removeLast();
          if (remember) {
            ref.read(chatProvider(widget.profile))
              ..clear()
              ..addAll(history);
          }
          question.clear();
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => failed = true);
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Widget field(String label, TextEditingController c) => TextField(
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => setState(() {}),
  );
  String net(WorkAdvice d) {
    try {
      return 'Scenario net · ${workMoney(scenarioNet(d, incoming.text, outgoing.text))}';
    } on ArgumentError {
      return 'Enter non-negative INR amounts with up to two decimals.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    final labels = switch (widget.profile) {
      ProfileType.business => ('Invoice collected', 'Additional payroll'),
      ProfileType.merchant => ('Additional sales', 'Purchase payment'),
      _ => ('Client payment', 'Project cost'),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.profile.title} · Coach'),
        actions: [
          IconButton(
            tooltip: 'Refresh figures',
            onPressed: busy ? null : () => ask(''),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (busy) ...[
                const LinearProgressIndicator(),
                const Text('Coach is checking your records…'),
              ],
              if (failed)
                TextButton(
                  onPressed: () => ask(''),
                  child: const Text('Could not update. Refresh figures'),
                ),
              if (d != null) ...[
                DashboardBanner(
                  'Health · ${d.month}',
                  'Net flow · ${workMoney(d.income - d.expenses)}',
                  art: const Padding(
                    padding: EdgeInsets.only(right: 18),
                    child: Icon(
                      Icons.insights_rounded,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
                  child: Text(d.health),
                ),
                const SizedBox(height: 12),
                if (phoneDemo) OpenConversation(widget.profile),
                FinsightSectionCard(
                  title: 'Ask about your records',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final topic in [
                            'Income',
                            'Spending',
                            'Operations',
                            'Forecast',
                            if (history.isNotEmpty) 'Tell me more',
                            if (local &&
                                history.isNotEmpty &&
                                history.first.$2.topic != 'unknown')
                              'What should I do next?',
                          ])
                            ActionChip(
                              label: Text(topic),
                              onPressed: busy ? null : () => ask(topic),
                            ),
                        ],
                      ),
                      TextField(
                        controller: question,
                        enabled: !busy,
                        maxLength: 240,
                        decoration: InputDecoration(
                          prefixIcon: Dictation(question, 240),
                          hintText: 'What changed last month?',
                          suffixIcon: IconButton(
                            tooltip: 'Ask Coach',
                            icon: const Icon(Icons.send_outlined),
                            onPressed: busy
                                ? null
                                : () {
                                    if (question.text.trim().isNotEmpty) {
                                      ask(question.text.trim());
                                    }
                                  },
                          ),
                        ),
                        onSubmitted: (v) {
                          if (v.trim().isNotEmpty) {
                            ask(v.trim());
                          }
                        },
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          phoneDemo ? 'Hybrid AI Coach' : 'Use local Ollama',
                        ),
                        subtitle: const Text(
                          phoneDemo
                              ? 'FLAN-T5 helps select tips. Your figures are calculated fresh. Turn off for calculations only.'
                              : 'For unmatched questions only. Sends your wording with numbers masked and the prior topic to the server’s local model. Omit private details.',
                        ),
                        value: local,
                        onChanged: busy
                            ? null
                            : (v) => setState(() {
                                local = v;
                                if (!v) groq = false;
                                model = null;
                              }),
                      ),
                      if (phoneDemo && local)
                        GroqConsent(
                          enabled: groq,
                          onChanged: busy
                              ? null
                              : (v) => setState(() => groq = v),
                        ),
                      if (local && !phoneDemo)
                        ref
                            .watch(localModelsProvider)
                            .when(
                              loading: () => const LinearProgressIndicator(),
                              error: (_, _) => TextButton(
                                onPressed: () =>
                                    ref.invalidate(localModelsProvider),
                                child: const Text('Ollama offline · Retry'),
                              ),
                              data: (models) => models.isEmpty
                                  ? const Text(
                                      'No approved local models installed',
                                    )
                                  : DropdownButton<String>(
                                      hint: const Text('Server default'),
                                      isExpanded: true,
                                      value: models.contains(model)
                                          ? model
                                          : null,
                                      items: [
                                        for (final m in models)
                                          DropdownMenuItem(
                                            value: m,
                                            child: Text(m),
                                          ),
                                      ],
                                      onChanged: busy
                                          ? null
                                          : (v) => setState(() => model = v),
                                    ),
                            ),
                      Text(
                        '${d.source} · $latency ms including network. Figures are calculated from your records.',
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Remember chat in this session'),
                        subtitle: const Text(
                          'Last ten replies for this profile. Cleared on sign out.',
                        ),
                        value: remember,
                        onChanged: (v) => setState(() {
                          remember = v;
                          ref.read(chatProvider(widget.profile))
                            ..clear()
                            ..addAll(v ? history : []);
                        }),
                      ),
                      if (phoneDemo && androidTools)
                        CoachNotebook(
                          widget.profile,
                          history.firstOrNull?.$1,
                          history.firstOrNull?.$2.reply,
                        ),
                      if (history.isNotEmpty)
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  history.clear();
                                  ref
                                      .read(chatProvider(widget.profile))
                                      .clear();
                                }),
                          child: const Text('Clear conversation'),
                        ),
                      for (final (q, a) in history) ...[
                        const Divider(),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Card(
                            color: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(q),
                            ),
                          ),
                        ),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(a.reply),
                          ),
                        ),
                        Text(
                          a.source,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                FinsightSectionCard(
                  title: 'What if?',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      const Text(
                        'Add hypothetical cash movements to this month’s net. Nothing is posted.',
                      ),
                      field('${labels.$1} (INR)', incoming),
                      field('${labels.$2} (INR)', outgoing),
                      Text(
                        net(d),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                FinsightSectionCard(
                  title: 'Forecast & accuracy',
                  child: Text(d.forecast),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
