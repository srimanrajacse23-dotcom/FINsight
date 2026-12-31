import '../../app/android_tools.dart' show deviceAction, androidTools;
import '../../shared/widgets/fin_motion.dart';
import '../../shared/widgets/fin_feedback.dart';
import '../payments/scanner.dart';
import '../dashboard/operations.dart';
import '../../finance/state/centre.dart';

import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../payments/request_view.dart';

import '../../finance/domain/freelance.dart';
import '../../finance/domain/money.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/retail_metrics.dart';
import '../../finance/domain/studio.dart';
import '../../finance/domain/work.dart';
import '../../finance/state/planner.dart';
import '../../finance/state/studio.dart';
import '../../finance/state/work.dart';
import '../../shared/widgets/finsight_section_card.dart';
import '../business/print_stub.dart'
    if (dart.library.js_interop) '../business/print_web.dart';
import '../personal/plan/editor.dart';

part 'forms.dart';
part 'freelance.dart';
part 'retail.dart';

class StudioWorkspace extends ConsumerStatefulWidget {
  const StudioWorkspace(this.profile, {this.initial = 'Overview', super.key});
  final String initial;
  final ProfileType profile;
  @override
  ConsumerState<StudioWorkspace> createState() => _StudioState();
}

class _StudioState extends ConsumerState<StudioWorkspace> {
  ProfileType get profile => widget.profile;
  bool get retail => profile == ProfileType.merchant;
  late String tab = widget.initial;
  String query = '';
  final search = TextEditingController();
  late StudioBook b;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void refresh() {
    ref.invalidate(studioProvider(profile));
    ref.invalidate(centreProvider(profile));
    ref.invalidate(searchProvider);
    ref.invalidate(workProvider(profile));
    ref.invalidate(workPageProvider);
    ref.invalidate(bookProvider(profile));
  }

  void go(String next, [String term = '']) {
    search.text = term;
    setState(() {
      tab = next;
      query = term.toLowerCase();
    });
  }

  bool matches(String text) => text.toLowerCase().contains(query);
  Widget card(String title, List<Widget> children) => FinsightSectionCard(
    title: title,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 9,
      children: children,
    ),
  );
  Widget actions(List<Widget> children) =>
      Wrap(spacing: 8, runSpacing: 5, children: children);
  Widget button(String label, VoidCallback run) =>
      FilledButton.tonal(onPressed: run, child: Text(label));
  Widget metric(String label, int amount) =>
      FinMetric(label, workMoney(amount));
  Widget historyTile(StudioRow h) {
    final parent =
        b.find('items', h.text('parent')) ?? b.find('docs', h.text('parent'));
    final info = [
      h.text('posted'),
      if (parent != null)
        parent.text('number').isEmpty ? parent.name : parent.text('number'),
      h.name,
      h.text('method'),
      h.text('reference'),
      if (h.n('units') > 0) '${h.n("units")} units',
      if (h.n('amount') > 0) workMoney(h.n('amount')),
    ];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(h.kind),
      subtitle: Text(info.where((s) => s.isNotEmpty).join(' · ')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tabs = retail
        ? [
            'Overview',
            'People',
            'Products',
            'Stock',
            'Sales',
            'Closing',
            'Insights',
          ]
        : ['Overview', 'Clients', 'Projects', 'Time', 'Invoices', 'Insights'];
    return Scaffold(
      appBar: AppBar(
        title: Text(retail ? 'Retail desk' : 'Freelance studio'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ref
                .watch(studioProvider(profile))
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => Center(
                    child: TextButton(
                      onPressed: refresh,
                      child: const Text('Workspace unavailable · Retry'),
                    ),
                  ),
                  data: (book) {
                    b = book;
                    final panels = ['Invoices', 'Sales'].contains(tab)
                        ? documents()
                        : retail
                        ? retailPanels(tab)
                        : freelancePanels(tab);
                    return FinReveal(
                      destination: tab,
                      distance: 6,
                      child: ListView.separated(
                        key: ValueKey(tab),
                        padding: const EdgeInsets.all(16),
                        itemCount: panels.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (_, index) => index > 0
                            ? panels[index - 1]
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 10,
                                children: [
                                  actions([
                                    if (!retail) OfficeButton(profile),
                                    for (final t in tabs)
                                      ChoiceChip(
                                        showCheckmark: false,
                                        label: Text(t),
                                        selected: tab == t,
                                        onSelected: (_) => go(t),
                                      ),
                                  ]),
                                  if ([
                                    'People',
                                    'Products',
                                    'Stock',
                                    'Sales',
                                    'Clients',
                                    'Projects',
                                    'Invoices',
                                  ].contains(tab))
                                    TextField(
                                      controller: search,
                                      onChanged: (s) => setState(
                                        () => query = s.toLowerCase(),
                                      ),
                                      decoration: InputDecoration(
                                        prefixIcon: const Icon(Icons.search),
                                        hintText: 'Search ${tab.toLowerCase()}',
                                        suffixIcon: query.isEmpty
                                            ? null
                                            : IconButton(
                                                tooltip: 'Clear',
                                                onPressed: () => go(tab),
                                                icon: const Icon(Icons.clear),
                                              ),
                                      ),
                                    ),
                                  if (panels.isEmpty)
                                    const Text('No matching records.'),
                                ],
                              ),
                      ),
                    );
                  },
                ),
          ),
        ),
      ),
    );
  }

  List<Widget> documents() {
    final docs = b.invoices.where(
      (d) => matches(
        [
          d.name,
          d.text('number'),
          d.text('party'),
          d.text('parent'),
          b.find('people', d.text('party'))?.name,
          b.find('items', d.text('parent'))?.name,
          ...d.rows('lines').map((l) => l.productLabel),
          ...d.rows('payments').map((p) => p.text('reference')),
        ].join(' '),
      ),
    );
    return [
      actions([
        if (retail)
          button('New sale', () => form('bill'))
        else
          button('Invoice a project', () => go('Projects')),
      ]),
      if (docs.isEmpty)
        Text(query.isEmpty ? 'No documents yet.' : 'No matching documents.'),
      for (final doc in docs) document(doc),
    ];
  }

  Widget document(StudioRow doc) {
    final customer = b.find('people', doc.text('party'));
    final project = b.find('items', doc.text('parent'));
    final number = doc.text('number');
    final returned = doc.yes('returned');
    final overdue =
        !retail && doc.due > 0 && doc.text('day').compareTo(b.today) < 0;
    final status = returned
        ? 'Returned'
        : doc.due == 0
        ? 'Paid'
        : overdue
        ? 'Overdue'
        : doc.n('paid') > 0
        ? 'Partial'
        : 'Open';
    final lines = [
      'From ${b.text("owner")} · ${doc.text("created")}',
      customer?.name ?? 'Walk-in customer',
      if (project != null) '${project.name} · ${doc.name} · ${doc.kind}',
      if (!retail) 'Due ${doc.text("day")}',
      if (doc.kind == 'hourly')
        '${doc.n("minutes")} min at ${workMoney(doc.n("rate"))} per hour',
      for (final l in doc.rows('lines'))
        '${l.productLabel} · ${l.n("units")} × ${workMoney(l.n("price"))}',
      if (retail)
        'Discount ${workMoney(doc.n("discount"))} · Tax ${workMoney(doc.n("taxAmount"))}',
    ];
    return card('$number · $status', [
      for (final v in lines) Text(v),
      metric('Total', doc.n('amount')),
      metric(returned ? 'Refund recorded' : 'Received', doc.n('paid')),
      metric('Balance', doc.due),
      actions([
        if (doc.due > 0) ...[
          button('Record payment', () => form('payment', parent: doc)),
          button('Payment QR', () => qr(doc)),
          if (!retail)
            button('Copy reminder', () async {
              try {
                await Clipboard.setData(
                  ClipboardData(
                    text:
                        'Invoice $number for ${project?.name} has a remaining balance of ${workMoney(doc.due)} due ${doc.text("day")}. Please confirm your payment status.',
                  ),
                );
                notify('Reminder copied. Nothing sent.');
              } on PlatformException {
                notify('Clipboard unavailable');
              }
            }),
        ],
        if (retail && doc.due == 0 && !returned)
          button('Return sale', () => form('return', parent: doc)),
        if (retail && androidTools)
          button('Bluetooth receipt', () async {
            final sent = await deviceAction('receipt', {
              'lines': [
                'FINsight - Simulation',
                'Invoice $number - $status',
                ...lines,
                'Total ${workMoney(doc.n("amount"))}',
                '${returned ? "Refund recorded" : "Paid"} ${workMoney(doc.n("paid"))}',
                'Balance ${workMoney(doc.due)}',
              ],
            });
            if (mounted) {
              notify(
                sent ? 'Receipt sent to printer' : 'Print unconfirmed. Check permission and paired Bluetooth printer before retrying.',
              );
            }
          }),
        if (canPrint)
          button(
            'Print / PDF',
            () => printSheet('Invoice $number · $status', [
              ...lines,
              'Total ${workMoney(doc.n("amount"))}',
              '${returned ? "Refund recorded" : "Paid"} ${workMoney(doc.n("paid"))}',
              'Balance   ${workMoney(doc.due)}',
              'FINsight · Simulation',
            ]),
          ),
      ]),
      for (final p in doc.rows('payments'))
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            '${p.text("method")} · ${workMoney(p.n("amount"))}${p.n("tender") > 0 ? " · Change ${workMoney(p.n('change'))}" : ""}',
          ),
          subtitle: Text(
            '${p.text("day")} · ${p.text("reference").isEmpty ? p.text("entry") : p.text("reference")}',
          ),
          trailing: canPrint
              ? IconButton(
                  tooltip: 'Print receipt',
                  icon: const Icon(Icons.print_outlined),
                  onPressed: () => printSheet('Receipt · $number', [
                    'From ${b.text("owner")}',
                    customer?.name ?? 'Walk-in customer',
                    p.text('day'),
                    p.text('method'),
                    workMoney(p.n('amount')),
                    p.text('reference'),
                    p.text('entry'),
                    if (returned) 'Refund recorded',
                    'FINsight · Simulation',
                  ]),
                )
              : null,
        ),
    ]);
  }

  void notify(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> qr(StudioRow doc) async {
    try {
      final code = await ref.read(studioRepository(profile)).qr(doc);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        animationStyle: finModalMotion(context),
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text('${doc.text("number")} · ${workMoney(doc.due)}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RequestView(code),
              const Text('Simulated FINsight payment · Single use · 24 hours'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      if (mounted) refresh();
    } catch (_) {
      notify('Cannot create QR. Refresh the balance and retry.');
    }
  }

  Future<void> form(String kind, {StudioRow? parent, StudioRow? party}) =>
      openForm(kind, parent: parent, party: party);
}
