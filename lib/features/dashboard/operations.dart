import '../../shared/widgets/fin_motion.dart';
import '../../shared/widgets/fin_feedback.dart';

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/domain/operations.dart';
import '../../finance/domain/profile.dart';
import '../../finance/state/business.dart';
import '../../finance/state/centre.dart';
import '../../finance/state/funds.dart';
import '../../finance/state/operations.dart';
import '../../finance/state/planner.dart';
import '../../finance/state/studio.dart';
import '../../finance/state/work.dart';
import '../../shared/widgets/finsight_section_card.dart';
import '../business/print_stub.dart'
    if (dart.library.js_interop) '../business/print_web.dart';
import '../personal/plan/editor.dart';

class OfficeButton extends StatelessWidget {
  const OfficeButton(this.profile, {super.key});
  final ProfileType profile;
  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    icon: Icon(
      profile == ProfileType.business
          ? Icons.badge_outlined
          : Icons.handshake_outlined,
    ),
    label: Text(
      profile == ProfileType.business
          ? 'Payroll & operations'
          : 'Proposals & retainers',
    ),
    onPressed: () => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => OfficeScreen(profile))),
  );
}

class OfficeScreen extends ConsumerStatefulWidget {
  const OfficeScreen(this.profile, {super.key});
  final ProfileType profile;
  @override
  ConsumerState<OfficeScreen> createState() => _OfficeState();
}

class _OfficeState extends ConsumerState<OfficeScreen> {
  ProfileType get p => widget.profile;
  bool get business => p == ProfileType.business;
  String? tab;
  String query = '';
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void refresh() {
    ref.invalidate(officeProvider(p));
    ref.invalidate(workProvider(p));
    ref.invalidate(workPageProvider);
    ref.invalidate(centreProvider(p));
    ref.invalidate(searchProvider);
    ref.invalidate(bookProvider(p));
    ref.invalidate(fundsProvider(p));
    if (business) {
      ref.invalidate(businessBooksProvider);
    } else {
      ref.invalidate(studioProvider(p));
    }
  }

  Future<void> edit(Office office, WorkCard card, Operation action) async {
    final fields = Fields();
    final key = GlobalKey<FormState>();
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    bool busy = false;
    String? error;
    final repo = ref.read(operationsRepository(p));
    final saved = await showDialog<bool>(
      context: context,
      animationStyle: finModalMotion(context),
      barrierDismissible: false,
      builder: (c) => StatefulBuilder(
        builder: (c, change) {
          Future<void> submit() async {
            if (busy || !key.currentState!.validate()) return;
            key.currentState!.save();
            change(() {
              busy = true;
              error = null;
            });
            try {
              final values = {
                for (final f in action.fields)
                  f.key: f.type == 'date'
                      ? localDate(fields.dates[f.label]!)
                      : encodeInput(f, fields[f.label]),
              };
              await repo.submit(
                id,
                office.version,
                action.kind,
                card.parent,
                values,
              );
              if (c.mounted) Navigator.pop(c, true);
            } catch (e) {
              if (c.mounted) {
                change(() {
                  busy = false;
                  error = e is StateError
                      ? e.message
                      : e is ArgumentError
                      ? e.message.toString()
                      : 'Refresh before trying again.';
                });
              }
            }
          }

          return PopScope(
            canPop: !busy,
            child: AlertDialog(
              scrollable: true,
              insetPadding: const EdgeInsets.all(14),
              title: Text(action.title),
              content: SizedBox(
                width: 440,
                child: Form(
                  key: key,
                  child: AbsorbPointer(
                    absorbing: busy,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        Text(
                          card.title,
                          style: Theme.of(c).textTheme.titleMedium,
                        ),
                        if (action.fields.isEmpty || action.kind == 'bill')
                          for (final line in card.lines) Text(line),
                        if (action.kind == 'approve')
                          Text(
                            business
                                ? 'This posts an overhead payable. It does not transfer funds.'
                                : 'Confirm that the client accepted these terms.',
                          ),
                        if (action.kind == 'payroll')
                          const Text(
                            'Enter adjustments in INR. Use zero when none apply. Review net pay in Approvals before posting.',
                          ),
                        if (action.kind == 'bill')
                          const Text(
                            'This consumes the unbilled hours shown for this month. Check all time entries before issuing.',
                          ),
                        for (final f in action.fields)
                          if (f.type == 'date')
                            fields.date(f.label, DateTime.parse(office.today))
                          else if (f.type.contains('|'))
                            fields.choice(f.label, f.type.split('|'))
                          else if (f.type == 'money')
                            fields.amount(f.label)
                          else
                            fields.text(
                              f.label,
                              initial: ['zero', 'percent'].contains(f.type)
                                  ? '0'
                                  : '',
                            ),
                        if (error != null)
                          Text(
                            error!,
                            style: TextStyle(
                              color: Theme.of(c).colorScheme.error,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(c, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: busy ? null : submit,
                  child: Text(busy ? 'Saving…' : 'Confirm'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (saved == true && mounted) {
      refresh();
      setState(() {
        if (action.kind == 'payroll' || action.kind == 'claim') {
          tab = 'Approvals';
        }
        if (action.kind == 'change') tab = 'Pipeline';
        query = '';
        search.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved · ${action.title}'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(business ? 'Payroll & operations' : 'Client work'),
      actions: [
        IconButton(
          onPressed: refresh,
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ref
            .watch(officeProvider(p))
            .when(
              skipLoadingOnRefresh: false,
              loading: () => const CircularProgressIndicator(),
              error: (_, _) => TextButton(
                onPressed: refresh,
                child: const Text('Could not load workspace · Retry'),
              ),
              data: (o) {
                final sections = {for (final c in o.cards) c.section};
                final current = tab ?? sections.first;
                final cards = o.cards
                    .where(
                      (c) =>
                          c.section == current &&
                          [
                            c.title,
                            ...c.lines,
                          ].join(' ').toLowerCase().contains(query),
                    )
                    .toList();
                return FinReveal(
                  destination: current,
                  distance: 6,
                  child: ListView.separated(
                    key: ValueKey(current),
                    padding: const EdgeInsets.all(16),
                    itemCount: cards.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(height: 14),
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 14,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final s in sections)
                                  ChoiceChip(
                                    label: Text(s),
                                    selected: current == s,
                                    onSelected: (_) => setState(() {
                                      tab = s;
                                      query = '';
                                      search.clear();
                                    }),
                                  ),
                              ],
                            ),
                            TextField(
                              controller: search,
                              onChanged: (v) => setState(
                                () => query = v.toLowerCase().trim(),
                              ),
                              decoration: InputDecoration(
                                prefixIcon: const Icon(Icons.search),
                                hintText: 'Search $current',
                                suffixIcon: canPrint && cards.isNotEmpty
                                    ? IconButton(
                                        tooltip: 'Print filtered report',
                                        icon: const Icon(Icons.print_outlined),
                                        onPressed: () => printSheet(
                                          '$current · ${o.today}',
                                          [
                                            for (final c in cards) ...[
                                              c.title,
                                              ...c.lines,
                                            ],
                                          ],
                                        ),
                                      )
                                    : null,
                              ),
                            ),
                            if (cards.isEmpty)
                              const Text('No matching records.'),
                          ],
                        );
                      }
                      final card = cards[i - 1];
                      return FinsightSectionCard(
                        title: card.title,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 8,
                          children: [
                            if (card.lines.length > 8)
                              ExpansionTile(
                                tilePadding: EdgeInsets.zero,
                                title: Text('${card.lines.length} records'),
                                children: [
                                  for (final line in card.lines)
                                    ListTile(title: Text(line)),
                                ],
                              )
                            else
                              for (final line in card.lines) Text(line),
                            if (canPrint &&
                                card.title.startsWith('Pay ') &&
                                card.lines.firstOrNull == 'Approved' &&
                                card.lines.any(
                                  (line) => line.startsWith('Base '),
                                ))
                              TextButton.icon(
                                onPressed: () =>
                                    printSheet('Payslip · ${card.title}', [
                                      ...card.lines,
                                      'Approved payroll calculation · check settlement separately',
                                    ]),
                                icon: const Icon(Icons.print),
                                label: const Text('Print payslip'),
                              ),
                            if (card.actions.isNotEmpty)
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final a in card.actions)
                                    FilledButton.tonal(
                                      onPressed: () => edit(o, card, a),
                                      child: Text(a.title),
                                    ),
                                ],
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
      ),
    ),
  );
}
