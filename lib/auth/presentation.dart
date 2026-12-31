import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../finance/domain/profile.dart';
import '../finance/domain/work.dart';
import '../finance/state/centre.dart';
import '../features/insights/centre.dart';
import '../features/insights/desk.dart';
import 'session.dart';

class DemoPresentation extends ConsumerStatefulWidget {
  const DemoPresentation({super.key});
  @override
  ConsumerState<DemoPresentation> createState() => _PresentationState();
}

class _PresentationState extends ConsumerState<DemoPresentation> {
  int step = 0;
  bool hide = true;
  late final owner = ref.read(apiProvider).user?['id'];
  @override
  Widget build(BuildContext context) {
    final current = ref.watch(sessionProvider).value;
    if (current?['simulation'] != true || current?['id'] != owner) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('Simulation ended. Close this presentation.'),
        ),
      );
    }
    final p = ProfileType.values[step];
    final data = ref.watch(centreProvider(p));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Demo walkthrough'),
        actions: [
          IconButton(
            tooltip: hide ? 'Reveal demo totals' : 'Hide demo totals',
            onPressed: () => setState(() => hide = !hide),
            icon: Icon(
              hide ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'FICTIONAL DATA   ·   ${step + 1} / 4',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(value: (step + 1) / 4),
                const SizedBox(height: 24),
                AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 240),
                  child: Column(
                    key: ValueKey(p),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        p.title,
                        style: Theme.of(context).textTheme.headlineLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(switch (p) {
                        ProfileType.personal => 'Review a month of expenses. Compare a savings challenge with the emergency reserve target.',
                        ProfileType.business => 'Show cash flow, then open Purchase approvals to explain how an order moves from approval to receipt.',
                        ProfileType.freelancer => 'Review client income concentration and compare the effect of losing one client in Client risk.',
                        ProfileType.merchant => 'Compare the recent sales pace with stock cover. Open Price change to explore a different selling price.',
                      }),
                      const SizedBox(height: 16),
                      data.when(
                        loading: () => const LinearProgressIndicator(),
                        error: (_, _) => TextButton(
                          onPressed: () => ref.invalidate(centreProvider(p)),
                          child: const Text('Retry demo totals'),
                        ),
                        data: (d) {
                          final m = d.report.months.first;
                          return Card(
                            color: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                            child: Padding(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(m.month),
                                  Text(
                                    hide
                                        ? 'Totals hidden'
                                        : 'Net ${workMoney(m.net)}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall,
                                  ),
                                  if (!hide)
                                    Text(
                                      'In ${workMoney(m.incoming)} · Out ${workMoney(m.outgoing)}',
                                    ),
                                  Text(
                                    '${d.alerts.length} alerts · ${d.calendar.length} calendar entries',
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Only this slide masks amounts. Opening a tool shows the simulation records.',
                      ),
                      DeskLink(p),
                      for (final page in [
                        CentrePage.reports,
                        CentrePage.coach,
                        CentrePage.calendar,
                      ])
                        ListTile(
                          leading: Icon(page.icon),
                          title: Text(page.label),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => openCentre(context, p, page),
                        ),
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: step == 0
                          ? null
                          : () => setState(() => step--),
                      child: const Text('Back'),
                    ),
                    FilledButton(
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        if (step == 3) {
                          Navigator.pop(context);
                        } else {
                          setState(() => step++);
                        }
                      },
                      child: Text(step == 3 ? 'Finish' : 'Next profile'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
