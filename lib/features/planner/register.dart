import '../../shared/widgets/workspace_tools.dart';
import 'market.dart';
import '../../finance/domain/money.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/domain/profile.dart';
import '../../finance/domain/tools.dart';
import '../../finance/domain/work.dart';
import '../../finance/state/planner.dart';
import '../../finance/state/work.dart';
import '../../shared/widgets/dashboard_design.dart';
import '../../shared/widgets/finsight_section_card.dart';
import '../personal/plan/editor.dart';

class RegisterLink extends StatelessWidget {
  const RegisterLink(this.profile, {this.claims = false, super.key});
  final ProfileType profile;
  final bool claims;
  @override
  Widget build(BuildContext context) {
    final (title, icon) = switch (profile) {
      ProfileType.personal =>
        claims
            ? ('Claims tracker', Icons.health_and_safety_outlined)
            : ('Virtual gold', Icons.savings_outlined),
      ProfileType.business => (
        'Invoices & payables',
        Icons.receipt_long_outlined,
      ),
      ProfileType.freelancer => ('Client projects', Icons.work_outline),
      ProfileType.merchant => (
        'Products & inventory',
        Icons.inventory_2_outlined,
      ),
    };
    return FilledButton.tonalIcon(
      icon: Icon(icon),
      label: Text(title),
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _Register(profile, title, claims),
        ),
      ),
    );
  }
}

void openGold(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        const _Register(ProfileType.personal, 'Virtual gold', false),
  ),
);

class _Register extends ConsumerWidget {
  const _Register(this.profile, this.title, this.claims);
  final ProfileType profile;
  final String title;
  final bool claims;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = bookProvider(profile);
    final personal = profile == ProfileType.personal;
    final gold = personal && !claims;
    Future<void> edit(
      String kind,
      String label, [
      PlanItem? item,
      int? marketPrice,
    ]) async {
      final key = 'plan${newId()}';
      final sale = kind == 'sale',
          product = kind == 'product',
          project = kind == 'project';
      final trade = kind == 'buy' || kind == 'sell';
      final priced = trade || kind == 'price' || sale;
      final units = product || kind == 'restock' || sale;
      final named = !personal && item == null;
      final dated = named && !product;
      final amount =
          dated || ['expense', 'collect', 'pay', 'reimbursed'].contains(kind);
      final posts = ['expense', 'collect', 'pay', 'sale'].contains(kind);
      final ok = await editRecord(
        context,
        label,
        (f) => [
          if (item != null) Text(item.name),
          if (posts)
            Text(
              'This records a ${profile.title} ${kind == "collect"
                  ? "receipt"
                  : kind == "pay"
                  ? "payment"
                  : kind}. No money moves.',
            ),
          if (personal)
            Text(
              gold
                  ? 'Review the price before saving. Simulated trades leave cash unchanged.'
                  : 'Updates the claim only. No cash entry is created.',
            ),
          if (named)
            f.text(
              product
                  ? 'Product'
                  : project
                  ? 'Client and project'
                  : kind == 'invoice'
                  ? 'Customer and reference'
                  : 'Supplier and reference',
            ),
          if (trade) f.text('Grams'),
          if (priced)
            f.amount(
              sale ? 'Unit sale price' : 'Price per gram',
              marketPrice == null ? null : MonetaryAmount(marketPrice),
            ),
          if (units) f.text('Units'),
          if (product) f.amount('Unit cost'),
          if (amount) f.amount('Amount'),
          if (project) f.text('Planned hours'),
          if (dated)
            f.date('Due', DateTime.now().add(const Duration(days: 30))),
        ],
        (_, f) async {
          await ref
              .read(plannerProvider)
              .record(
                profile,
                key,
                kind,
                name: named ? f.values.values.first.trim() : null,
                parent: item?.id,
                mg: trade ? milligrams(f['Grams']) : null,
                price: priced
                    ? f.money(sale ? 'Unit sale price' : 'Price per gram').minor
                    : null,
                units: units ? positiveUnits(f['Units']) : null,
                cost: product ? f.money('Unit cost').minor : null,
                hours: project ? positiveUnits(f['Planned hours']) : null,
                amount: amount ? f.money('Amount').minor : null,
                due: dated ? localDate(f.dates['Due']!) : null,
              );
        },
        action: label,
        success: 'Record saved',
      );
      if (ok && context.mounted) {
        ref.invalidate(provider);
        if (posts) {
          ref.invalidate(workProvider(profile));
          ref.invalidate(workPageProvider);
        }
      }
    }

    Widget action(String key, String label, [PlanItem? item]) => OutlinedButton(
      onPressed: () => edit(key, label, item),
      child: Text(label),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(provider),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ref
                .watch(provider)
                .when(
                  loading: () => const WorkspaceStatus('records'),
                  error: (_, _) => WorkspaceStatus(
                    'records',
                    retry: () => ref.invalidate(provider),
                  ),
                  data: (book) {
                    final g = book.gold;
                    final items = book.items
                        .where(
                          (item) =>
                              !personal || (claims && item.kind == 'claim'),
                        )
                        .toList();
                    final activity = book.activity.where(
                      (entry) =>
                          !personal ||
                          (gold
                              ? const {
                                  'price',
                                  'buy',
                                  'sell',
                                }.contains(entry.kind)
                              : const {
                                  'claim',
                                  'declined',
                                  'reimbursed',
                                }.contains(entry.kind)),
                    );
                    final open = items.fold<int>(
                      0,
                      (n, r) =>
                          n +
                          (r.closed ? 0 : r.amount - r.paid) *
                              (r.kind == 'payable' ? -1 : 1),
                    );
                    final sales = items.fold<int>(0, (n, r) => n + r.paid);
                    final costs = items.fold<int>(0, (n, r) => n + r.expenses);
                    final stock = items.fold<int>(0, (n, r) => n + r.units);
                    return ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        if (gold) ...[
                          DashboardBanner(
                            grams(g.mg),
                            'Saved valuation · ${workMoney(g.value)}\nUnrealised change · ${workMoney(g.value - g.cost)}',
                            art: const Padding(
                              padding: EdgeInsets.all(12),
                              child: Icon(
                                Icons.stacked_bar_chart_rounded,
                                color: Color(0xffffdb87),
                                size: 62,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          GoldMarket(
                            g,
                            (price) => edit(
                              'price',
                              'Review market price',
                              null,
                              price,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FinsightSectionCard(
                            title: 'Portfolio overview',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Holding cost · ${workMoney(g.cost)}\nRealised change · ${workMoney(g.realised)}',
                                ),
                                if (g.updated != null)
                                  Text(
                                    'Saved price · ${workMoney(g.price)} / g\nUpdated ${localDate(g.updated!)}',
                                  ),
                                const Text(
                                  'Simulated trades only. Values use the last entered price.',
                                ),
                              ],
                            ),
                          ),
                        ] else
                          DashboardBanner(
                            profile == ProfileType.merchant
                                ? '$stock units on hand'
                                : claims
                                ? '${items.where((r) => !r.closed).length} open claims'
                                : '${workMoney(open)} outstanding',
                            profile == ProfileType.merchant
                                ? 'Product sales · ${workMoney(sales)}\nGross margin before returns · ${workMoney(sales - costs)}\nRefunds do not return stock automatically.'
                                : claims
                                ? 'Add a claim from a policy in Plan. Decisions do not alter the ledger.'
                                : profile == ProfileType.business
                                ? 'Receivables less payables. Cash changes only when a payment is recorded.'
                                : 'Project receipts less expenses · ${workMoney(sales - costs)}',
                          ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (gold) ...[
                              action('buy', 'Buy gold'),
                              if (g.mg > 0) action('sell', 'Sell gold'),
                              action('price', 'Update price'),
                            ],
                            if (profile == ProfileType.business) ...[
                              action('invoice', 'New invoice'),
                              action('payable', 'New payable'),
                            ],
                            if (profile == ProfileType.freelancer)
                              action('project', 'New project'),
                            if (profile == ProfileType.merchant)
                              action('product', 'Add product'),
                          ],
                        ),
                        if (!gold && items.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 18),
                            child: Text('No records yet.'),
                          ),
                        for (final r in items) ...[
                          const SizedBox(height: 12),
                          FinsightSectionCard(
                            title: r.name,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (r.kind == 'product') ...[
                                  Text(
                                    '${r.units} units · Cost ${workMoney(r.cost)} each${r.units <= 3 ? " · Low stock" : ""}',
                                  ),
                                  Text(
                                    'Sales ${workMoney(r.paid)} · Margin ${workMoney(r.paid - r.expenses)}',
                                  ),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      if (r.units > 0)
                                        action('sale', 'Record sale', r),
                                      action('restock', 'Restock', r),
                                    ],
                                  ),
                                ] else ...[
                                  Text(
                                    '${r.kind.toUpperCase()} · ${workMoney(r.amount)}',
                                  ),
                                  if (r.due != null)
                                    Text(
                                      'Due ${r.due}${!r.closed && r.due!.compareTo(localDate(DateTime.now())) < 0 ? " · Overdue" : ""}',
                                    ),
                                  Text(
                                    claims
                                        ? (r.closed
                                              ? r.paid > 0
                                                    ? 'Reimbursed ${workMoney(r.paid)}'
                                                    : 'Declined'
                                              : 'Pending')
                                        : 'Paid ${workMoney(r.paid)} · Remaining ${workMoney(r.amount - r.paid)}',
                                  ),
                                  if (r.hours > 0)
                                    Text(
                                      'Expenses ${workMoney(r.expenses)} · Net per planned hour ${workMoney((r.paid - r.expenses) ~/ r.hours)}',
                                    ),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      if (!r.closed)
                                        if (claims) ...[
                                          action('reimbursed', 'Reimburse', r),
                                          action('declined', 'Decline', r),
                                        ] else if (r.kind == 'payable')
                                          action('pay', 'Record payment', r)
                                        else
                                          action(
                                            'collect',
                                            'Record receipt',
                                            r,
                                          ),
                                      if (r.hours > 0)
                                        action('expense', 'Project expense', r),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        if (activity.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          ExpansionTile(
                            title: Text(
                              gold
                                  ? 'Gold history'
                                  : claims
                                  ? 'Claim history'
                                  : 'Recent profile activity',
                            ),
                            children: [
                              for (final a in activity)
                                ListTile(title: Text(a.label)),
                            ],
                          ),
                        ],
                      ],
                    );
                  },
                ),
          ),
        ),
      ),
    );
  }
}
