import 'operations.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/domain/profile.dart';
import '../../finance/domain/work.dart';
import '../../finance/state/business.dart';
import '../../finance/state/work.dart';
import '../../finance/state/studio.dart';
import '../../finance/state/centre.dart';
import '../../shared/navigation/dashboard_tab.dart';
import '../../shared/widgets/finsight_section_card.dart';
import '../business/workspace.dart';
import '../studio/workspace.dart';
import '../insights/centre.dart';
import 'funds.dart';
import 'work_screen.dart';

class WorkDestination extends StatelessWidget {
  const WorkDestination(this.p, this.tab, {super.key});
  final ProfileType p;
  final DashboardTab tab;
  @override
  Widget build(BuildContext context) {
    if (tab == DashboardTab.home) {
      return WorkScreen(profile: p, tab: tab, highlights: WorkHighlights(p));
    }
    if (tab == DashboardTab.coach) {
      return MoneyCentre(p, initial: CentrePage.coach);
    }
    final area = switch ((p, tab)) {
      (ProfileType.business, DashboardTab.pay) => const BusinessWorkspace(
        initial: 'Invoices',
      ),
      (ProfileType.business, DashboardTab.track) => const BusinessWorkspace(
        initial: 'Statements',
      ),
      (ProfileType.freelancer, DashboardTab.pay) => StudioWorkspace(
        p,
        initial: 'Clients',
      ),
      (ProfileType.freelancer, DashboardTab.track) => StudioWorkspace(
        p,
        initial: 'Projects',
      ),
      (ProfileType.merchant, DashboardTab.pay) => StudioWorkspace(
        p,
        initial: 'Sales',
      ),
      (ProfileType.merchant, DashboardTab.track) => StudioWorkspace(
        p,
        initial: 'Stock',
      ),
      _ => FundsScreen(p),
    };
    return Column(
      children: [
        Center(
          child: Wrap(
            spacing: 8,
            children: [
              for (final old in [
                DashboardTab.pay,
                DashboardTab.track,
                DashboardTab.plan,
              ])
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (c) => Scaffold(
                        appBar: AppBar(title: Text(p.title)),
                        body: WorkScreen(profile: p, tab: old),
                      ),
                    ),
                  ),
                  child: Text(switch (old) {
                    DashboardTab.pay => 'Payments',
                    DashboardTab.track => 'Activity',
                    _ => 'Targets',
                  }),
                ),
            ],
          ),
        ),
        Expanded(child: area),
      ],
    );
  }
}

class WorkHighlights extends ConsumerWidget {
  const WorkHighlights(this.p, {super.key});
  final ProfileType p;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final business = p == ProfileType.business;
    final merchant = p == ProfileType.merchant;
    final book = ref.watch(workProvider(p)).requireValue;
    final summary = business
        ? ref
              .watch(businessBooksProvider)
              .whenData(
                (b) => [
                  ('Receivables', workMoney(b.balance('Receivables'))),
                  ('Payables', workMoney(-b.balance('Payables'))),
                  ('Overdue', '${b.documents.where(b.overdue).length}'),
                ],
              )
        : ref
              .watch(studioProvider(p))
              .whenData(
                (b) => merchant
                    ? [
                        ('Today', workMoney(b.n('daily'))),
                        ('Stock value', workMoney(b.n('stock'))),
                        (
                          'Low stock',
                          '${b.all("items").where((i) => i.n("units") <= i.n("minimum")).length} items',
                        ),
                      ]
                    : [
                        ('Open invoices', workMoney(b.dueTotal)),
                        (
                          'Unbilled',
                          '${b.unbilledMinutes ~/ 60}h ${b.unbilledMinutes % 60}m',
                        ),
                        ('Projects', '${b.all("items").length}'),
                      ],
              );
    final alerts = ref
        .watch(centreProvider(p))
        .value
        ?.alerts
        .where((e) => !e.read)
        .toList();
    final max = book.months.fold<int>(
      1,
      (m, r) => r.incoming > m ? r.incoming : m,
    );
    void show(Widget screen) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => screen));
    return FinsightSectionCard(
      title: business
          ? 'Collections & commitments'
          : merchant
          ? 'Shop floor'
          : 'Work in progress',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          summary.when(
            data: (lines) => Wrap(
              spacing: 24,
              runSpacing: 10,
              children: [
                for (final (label, value) in lines)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label),
                      Text(
                        value,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
              ],
            ),
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => TextButton(
              onPressed: () {
                if (business) {
                  ref.invalidate(businessBooksProvider);
                } else {
                  ref.invalidate(studioProvider(p));
                }
              },
              child: const Text('Refresh overview'),
            ),
          ),
          if (!merchant) OfficeButton(p),
          Wrap(
            spacing: 6,
            children: [
              for (final section
                  in business
                      ? ['Invoices', 'People', 'Journal']
                      : merchant
                      ? ['Sales', 'Stock', 'Closing']
                      : ['Projects', 'Time', 'Invoices'])
                ActionChip(
                  label: Text(section),
                  onPressed: () => show(
                    business
                        ? BusinessWorkspace(initial: section)
                        : StudioWorkspace(p, initial: section),
                  ),
                ),
              ActionChip(
                label: const Text('Accounts & budgets'),
                onPressed: () => show(FundsScreen(p)),
              ),
            ],
          ),
          if (alerts != null && alerts.isNotEmpty)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.notifications_outlined),
              title: Text(alerts.first.title),
              subtitle: Text('${alerts.length} unread · Review alerts'),
              onTap: () => openCentre(context, p, CentrePage.alerts),
            ),
          Text('${p.credit}s · Six months'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final m in book.months.reversed)
                Expanded(
                  child: Tooltip(
                    message: '${m.month} · ${workMoney(m.incoming)}',
                    child: InkWell(
                      onTap: () => openCentre(context, p, CentrePage.reports),
                      child: Column(
                        children: [
                          Container(
                            height: 3 + 45 * m.incoming / max,
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          Text(m.month.split('-').last),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
