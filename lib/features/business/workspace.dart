import '../../shared/widgets/fin_motion.dart';
import '../../shared/widgets/fin_feedback.dart';
import '../dashboard/operations.dart';
import '../../finance/state/centre.dart';

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../payments/request_view.dart';

import '../../finance/domain/business.dart';
import '../../finance/domain/money.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/work.dart';
import '../../finance/state/business.dart';
import '../../finance/state/planner.dart';
import '../../finance/state/work.dart';
import '../../shared/widgets/finsight_section_card.dart';
import 'print_stub.dart' if (dart.library.js_interop) 'print_web.dart';

class BusinessWorkspace extends ConsumerStatefulWidget {
  const BusinessWorkspace({this.initial = 'Overview', super.key});
  final String initial;
  @override
  ConsumerState<BusinessWorkspace> createState() => _Workspace();
}

class _Workspace extends ConsumerState<BusinessWorkspace> {
  late String tab = widget.initial;
  String query = '';
  late BusinessBooks books;
  void refresh() {
    ref.invalidate(businessBooksProvider);
    ref.invalidate(centreProvider(ProfileType.business));
    ref.invalidate(searchProvider);
    ref.invalidate(workProvider(ProfileType.business));
    ref.invalidate(workPageProvider);
    ref.invalidate(bookProvider(ProfileType.business));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Business books'),
        actions: [
          IconButton(
            onPressed: refresh,
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ref
                .watch(businessBooksProvider)
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => Center(
                    child: TextButton(
                      onPressed: refresh,
                      child: const Text('Books unavailable · Retry'),
                    ),
                  ),
                  data: (b) {
                    books = b;
                    final items = switch (tab) {
                      'Overview' => overview(),
                      'Statements' => statements(),
                      'Journal' => [
                        for (final j in b.journal)
                          ListTile(
                            title: Text(j.label),
                            subtitle: Text(
                              '${j.day} · Dr ${j.debit} / Cr ${j.credit}',
                            ),
                            trailing: Text(workMoney(j.amount)),
                          ),
                      ],
                      'People' => [
                        actions([
                          const OfficeButton(ProfileType.business),
                          button('Add customer', () => form('customer')),
                          button('Add vendor', () => form('vendor')),
                        ]),
                        for (final p in b.parties)
                          if (matches('${p.name} ${p.contact} ${p.kind}'))
                            person(p),
                      ],
                      _ => [
                        actions([
                          button('New invoice', () => form('invoice')),
                          button('New payable', () => form('payable')),
                          button('Save draft', () => form('draft')),
                        ]),
                        for (final d in b.documents)
                          if (matches(
                            '${d.number} ${d.name} ${d.kind} ${b.party(d.party)?.name}',
                          ))
                            document(d),
                      ],
                    };
                    return FinReveal(
                      destination: tab,
                      distance: 6,
                      child: ListView.separated(
                        key: ValueKey(tab),
                        padding: const EdgeInsets.all(16),
                        itemCount: items.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (_, i) => i > 0
                            ? items[i - 1]
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  actions([
                                    for (final t in [
                                      'Overview',
                                      'People',
                                      'Invoices',
                                      'Statements',
                                      'Journal',
                                    ])
                                      ChoiceChip(
                                        label: Text(t),
                                        selected: t == tab,
                                        onSelected: (_) => setState(() {
                                          if (t != tab) query = '';
                                          tab = t;
                                        }),
                                      ),
                                  ]),
                                  if (['People', 'Invoices'].contains(tab))
                                    TextFormField(
                                      initialValue: query,
                                      key: ValueKey(tab),
                                      decoration: InputDecoration(
                                        prefixIcon: const Icon(Icons.search),
                                        hintText: 'Search ${tab.toLowerCase()}',
                                      ),
                                      onChanged: (s) => setState(
                                        () => query = s.toLowerCase(),
                                      ),
                                    ),
                                  if (items.isEmpty ||
                                      items.length == 1 &&
                                          ['People', 'Invoices'].contains(tab))
                                    const Text('No matching records yet.'),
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

  bool matches(String value) => value.toLowerCase().contains(query);
  Widget actions(List<Widget> children) =>
      Wrap(spacing: 8, runSpacing: 5, children: children);
  Widget button(String label, VoidCallback run) =>
      FilledButton.tonal(onPressed: run, child: Text(label));
  Widget card(String title, List<Widget> items) => FinsightSectionCard(
    title: title,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: items,
    ),
  );
  Widget metric(String label, int amount) =>
      FinMetric(label, workMoney(amount));
  List<Widget> overview() {
    final b = books;
    final lateDocs = b.documents.where(b.overdue);
    final open =
        b.documents.where((d) => d.remaining > 0 && d.issued != null).toList()
          ..sort((a, b) => a.due.compareTo(b.due));
    final burn = b.forecastExpenses - b.forecastRevenue;
    final be = b.breakEven;
    final customers = [
      for (final p in b.parties)
        if (p.kind == 'customer')
          (
            name: p.name,
            total: b
                .active(p.id)
                .fold<int>(0, (n, d) => n + d.amount - d.credited),
          ),
    ]..sort((a, b) => b.total.compareTo(a.total));
    return [
      card('Financial health · all time', [
        Text(
          b.errors.isNotEmpty
              ? 'Reconciliation needed'
              : b.balance('Cash') < 0 || b.balance('Bank') < 0
              ? 'Check negative account balances'
              : lateDocs.isNotEmpty
              ? 'Overdue payments need review'
              : b.net < 0
              ? 'Operating loss'
              : 'No current cash or overdue alerts',
        ),
        metric('Revenue', b.revenue),
        metric('Expenses', b.expenses),
        metric('Gross profit', b.gross),
        metric('Net profit', b.net),
        if (b.revenue > 0)
          Text('Net margin ${(100 * b.net / b.revenue).toStringAsFixed(1)}%'),
        metric('Cash flow', b.funds),
        for (final a in ['Cash', 'Bank']) metric(a, b.balance(a)),
        metric('Receivables', b.balance('Receivables')),
        metric('Payables', -b.balance('Payables')),
      ]),
      card('Due dates · ${lateDocs.length} overdue', [
        if (open.isEmpty) const Text('No outstanding balances.'),
        for (final d in open.take(5))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${d.number} · ${d.name}'),
            subtitle: Text(
              '${b.overdue(d) ? "Overdue" : "Due"} ${d.due} · ${workMoney(d.remaining)}',
            ),
            onTap: () => setState(() {
              tab = 'Invoices';
              query = d.number.toLowerCase();
            }),
          ),
      ]),
      card('Monthly trends', [
        for (final m in b.months)
          Text(
            '${m.month}   Revenue ${workMoney(m.revenue)}   Expenses ${workMoney(m.expenses)}',
          ),
        const Divider(),
        const Text(
          'Next month · mean of the last three closed months, including empty months',
        ),
        metric('Revenue estimate', b.forecastRevenue),
        metric('Expense estimate', b.forecastExpenses),
        Text(
          burn > 0
              ? 'Runway ≈ ${(max(0, b.funds) / burn).toStringAsFixed(1)} months at projected loss'
              : 'No projected monthly loss',
        ),
        if (be != null && be <= 9007199254740991)
          metric('Break-even revenue', be)
        else
          const Text('Break-even unavailable'),
        const Text(
          'Assumes direct costs vary with revenue and overheads stay fixed. Runway assumes prompt settlement.',
        ),
        if (customers.isNotEmpty && b.revenue > 0)
          Text(
            'Largest linked customer · ${customers.first.name} · ${(100 * customers.first.total / b.revenue).toStringAsFixed(1)}% of revenue',
          ),
      ]),
    ];
  }

  List<Widget> statements() {
    final b = books;
    return [
      card('Reconciliation', [
        Text(
          '${b.matched} matched settlements · ${b.errors.isEmpty ? "Books balanced" : b.errors.join(", ")}',
        ),
        const Text(
          'Standalone entries use Bank. Legacy payments are overheads unless linked to a bill.',
        ),
      ]),
      card('Profit and loss · all time', [
        metric('Revenue', b.revenue),
        metric('Direct costs', b.balance('Direct costs')),
        metric('Gross profit', b.gross),
        metric('Overheads', b.balance('Overheads')),
        metric('Net profit', b.net),
      ]),
      card('Balance sheet · ${b.today}', [
        for (final a in ['Cash', 'Bank', 'Receivables'])
          metric(a, b.balance(a)),
        metric('Assets', b.funds + b.balance('Receivables')),
        metric('Liabilities', -b.balance('Payables')),
        metric('Retained earnings', b.net),
      ]),
      card('Operating cash flow', [
        metric('Received', b.receipts),
        metric('Paid', b.receipts - b.funds),
        metric('Net movement', b.funds),
      ]),
      card('Trial balance · chart of accounts', [
        for (final t in b.trial)
          ExpansionTile(
            title: Text(t.account),
            subtitle: Text(
              'Dr ${workMoney(max(0, t.balance))} · Cr ${workMoney(max(0, -t.balance))}',
            ),
            children: [
              for (final j in b.journal.where(
                (j) => j.debit == t.account || j.credit == t.account,
              ))
                ListTile(
                  title: Text(j.label),
                  subtitle: Text(
                    '${j.day} · ${j.debit == t.account ? "Dr" : "Cr"} ${workMoney(j.amount)}',
                  ),
                ),
            ],
          ),
        metric(
          'Total per side',
          b.trial.fold<int>(0, (n, t) => n + max(0, t.balance)),
        ),
      ]),
    ];
  }

  Widget person(Party p) {
    final docs = books.active(p.id);
    return card(p.name, [
      Text('${p.kind} · ${p.contact ?? "No contact"}'),
      metric(
        p.kind == 'vendor' ? 'Purchases' : 'Invoiced',
        docs.fold(0, (n, d) => n + d.amount - d.credited),
      ),
      metric('Paid', docs.fold(0, (n, d) => n + d.paid)),
      metric('Outstanding', docs.fold(0, (n, d) => n + d.remaining)),
      actions([
        button('Edit contact', () => form('edit', party: p)),
        button(
          p.kind == 'vendor' ? 'New payable' : 'New invoice',
          () => form(p.kind == 'vendor' ? 'payable' : 'invoice', party: p),
        ),
      ]),
      for (final d in docs)
        TextButton(
          onPressed: () => setState(() {
            tab = 'Invoices';
            query = d.number.toLowerCase();
          }),
          child: Text(
            '${d.number} · ${d.due} · ${workMoney(d.remaining)} left',
          ),
        ),
    ]);
  }

  Widget document(Document d) {
    final p = books.party(d.party);
    final open = d.remaining > 0 && d.issued != null;
    final invoice = d.kind == 'invoice';
    final title = '${d.number} · ${d.kind}';
    final header = [
      'From ${books.owner}',
      if (p != null) '${p.kind} · ${p.name}  ${p.contact ?? ""}',
      d.name,
      ...d.breakdown,
      'Issued ${d.issued ?? "—"}   /   Due ${d.due}',
    ];
    return card(title, [
      Text('${p?.name ?? "Unassigned"} · ${d.name}'),
      Text(
        '${books.overdue(d) ? "Overdue" : "Due"} ${d.due} · Issued ${d.issued ?? "—"}',
      ),
      for (final line in d.breakdown) Text(line),
      metric('Total', d.amount),
      if (d.credited > 0) metric('Credits', d.credited),
      metric('Paid', d.paid),
      if (d.kind != 'cancelled') metric('Remaining', d.remaining),
      actions([
        if (p == null && open)
          button('Link contact', () => form('link', doc: d)),
        if (d.kind == 'draft')
          button('Edit draft', () => form('revise', doc: d, party: p)),
        if (d.kind == 'draft')
          button('Issue invoice', () => form('issue', doc: d)),
        if (open)
          button(
            invoice ? 'Record receipt' : 'Record payment',
            () => form(invoice ? 'collect' : 'pay', doc: d),
          ),
        if (open && invoice) ...[
          button('Payment QR', () => qr(d)),
          if (books.overdue(d))
            button('Copy reminder', () async {
              try {
                await Clipboard.setData(
                  ClipboardData(
                    text:
                        'Invoice ${d.number} from ${books.owner} was due on ${d.due}. The remaining balance is ${workMoney(d.remaining)}. Please confirm your payment status. Thank you.',
                  ),
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Reminder copied. Nothing was sent.'),
                    ),
                  );
                }
              } on PlatformException {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Clipboard unavailable. Check clipboard permissions.',
                      ),
                    ),
                  );
                }
              }
            }),
          button('Credit note', () => form('credit', doc: d)),
        ],
        if (d.kind != 'cancelled' && d.paid == 0 && d.credited == 0)
          button('Cancel document', () => form('cancel', doc: d)),
        if (canPrint)
          button(
            'Print / PDF',
            () => printSheet(title, [
              ...header,
              'Amount   ${workMoney(d.amount)}',
              'Credits   ${workMoney(d.credited)}',
              'Paid   ${workMoney(d.paid)}',
              'Balance   ${workMoney(d.remaining)}',
              'FINsight · Simulated business records',
            ]),
          ),
      ]),
      for (final h in d.history)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            '${h.day} · ${h.kind} ${h.amount == null ? "" : workMoney(h.amount!)}',
          ),
          subtitle: Text(
            '${h.method ?? h.reason ?? ""} ${h.reference ?? h.id}',
          ),
          onTap: canPrint && h.amount != null && h.kind != 'revise'
              ? () => printSheet(
                  h.kind == 'credit' ? 'Credit note' : 'Payment receipt',
                  [
                    ...header,
                    d.number,
                    h.day,
                    '${h.method ?? h.reason ?? ""}  ${workMoney(h.amount!)}',
                    'Reference ${h.reference ?? h.id}',
                    'Simulated · FINsight',
                  ],
                )
              : null,
          trailing: canPrint && h.amount != null && h.kind != 'revise'
              ? const Icon(Icons.print_outlined)
              : null,
        ),
    ]);
  }

  Future<void> qr(Document d) async {
    try {
      final code = await ref.read(businessRepositoryProvider).request(d);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        animationStyle: finModalMotion(context),
        builder: (context) => AlertDialog(
          title: Text('${d.number} · ${workMoney(d.remaining)}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RequestView(code),
                const Text('Simulated · Single use · Valid for 24 hours'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      if (mounted) refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not create QR. Refresh the invoice.'),
          ),
        );
      }
    }
  }

  Future<void> form(String kind, {Party? party, Document? doc}) async {
    final contact = ['customer', 'vendor', 'edit'].contains(kind);
    final newDoc = ['invoice', 'payable', 'draft', 'revise'].contains(kind);
    final payment = ['pay', 'collect'].contains(kind);
    final vendor = kind == 'payable' || doc?.kind == 'payable';
    final people = books.parties
        .where((p) => p.kind == (vendor ? 'vendor' : 'customer'))
        .toList();
    String? selected = party?.id;
    String
    name = contact
        ? party?.name ?? ''
        : kind == 'revise'
        ? doc!.name
        : '',
    detail = contact ? party?.contact ?? '' : '',
    method = 'Bank',
    category = 'Overheads',
    due = kind == 'revise' ? doc!.due : books.today,
    amount = kind == 'revise'
        ? '${doc!.amount ~/ 100}.${(doc.amount % 100).toString().padLeft(2, '0')}'
        : '',
    error = '';
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    bool busy = false;
    final title = const {
      'issue': 'Issue invoice',
      'cancel': 'Cancel document',
      'credit': 'Credit note',
      'link': 'Link contact',
      'collect': 'Record receipt',
      'pay': 'Record payment',
      'edit': 'Edit contact',
      'draft': 'Save draft',
      'revise': 'Edit draft',
      'invoice': 'New invoice',
      'payable': 'New payable',
      'customer': 'Add customer',
      'vendor': 'Add vendor',
    }[kind]!;
    final saved = await showDialog<bool>(
      context: context,
      animationStyle: finModalMotion(context),
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          Widget field(
            String label,
            String value,
            ValueChanged<String> change,
          ) => TextFormField(
            initialValue: value,
            enabled: !busy,
            maxLength: 100,
            decoration: InputDecoration(labelText: label, counterText: ''),
            onChanged: (v) => change(v.trim()),
          );
          Widget choices(
            String label,
            List<String> options,
            String value,
            ValueChanged<String> change,
          ) => DropdownButtonFormField<String>(
            initialValue: value,
            decoration: InputDecoration(labelText: label),
            items: [
              for (final o in options)
                DropdownMenuItem(value: o, child: Text(o)),
            ],
            onChanged: (v) => change(v!),
          );
          Future<void> submit() async {
            final n = parseAmount(amount)?.minor;
            void fail(String message) => update(() {
              error = message;
              busy = false;
            });
            if ((newDoc || kind == 'link') && selected == null) {
              return fail('Choose a contact first.');
            }
            if ((newDoc || contact || kind == 'credit') && name.isEmpty) {
              return fail('Enter a name or description.');
            }
            if ((newDoc || payment || kind == 'credit') &&
                (n == null || !newDoc && doc != null && n > doc.remaining)) {
              return fail('Enter a positive amount within the balance.');
            }
            if (payment && method == 'Bank' && detail.isEmpty) {
              return fail('Enter a bank reference.');
            }
            update(() => busy = true);
            try {
              await ref.read(businessRepositoryProvider).record(kind, id, {
                if (doc != null) 'parent': doc.id,
                if (kind == 'edit') 'parent': party!.id,
                if (newDoc || kind == 'link') 'party': selected,
                if (name.isNotEmpty) 'name': name,
                if (detail.isNotEmpty)
                  (contact ? 'contact' : 'reference'): detail,
                if (newDoc) 'due': due,
                if (kind == 'payable') 'category': category,
                if (payment) 'method': method,
                'amount': ?n,
              });
              if (context.mounted) Navigator.pop(context, true);
            } catch (e) {
              if (context.mounted) {
                fail(
                  e is StateError
                      ? e.message
                      : 'Could not save. Check your connection.',
                );
              }
            }
          }

          return PopScope(
            canPop: !busy,
            child: AlertDialog(
              scrollable: true,
              title: Text(title),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 12,
                  children: [
                    if (doc != null)
                      Text(
                        '${doc.number} · ${doc.name} · ${workMoney(doc.remaining)}',
                      ),
                    if (kind == 'cancel')
                      const Text(
                        'This permanently cancels the document and reverses any accrual.',
                      ),
                    if (newDoc || kind == 'link')
                      if (people.isEmpty)
                        Text(
                          'Add a ${vendor ? "vendor" : "customer"} under People first.',
                        )
                      else
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: selected,
                          decoration: InputDecoration(
                            labelText: vendor ? 'Vendor' : 'Customer',
                          ),
                          items: [
                            for (final p in people)
                              DropdownMenuItem(
                                value: p.id,
                                child: Text(p.name),
                              ),
                          ],
                          onChanged: (v) => selected = v,
                        ),
                    if (contact || newDoc || kind == 'credit')
                      field(
                        contact
                            ? 'Name'
                            : kind == 'credit'
                            ? 'Reason'
                            : 'Description',
                        name,
                        (v) => name = v,
                      ),
                    if (contact)
                      field('Email or phone', detail, (v) => detail = v),
                    if (newDoc || payment || kind == 'credit')
                      field('Amount (INR)', amount, (v) => amount = v),
                    if (kind == 'payable')
                      choices(
                        'Expense category',
                        ['Overheads', 'Direct costs'],
                        category,
                        (v) => category = v,
                      ),
                    if (newDoc)
                      TextButton(
                        onPressed: () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: DateTime.parse(due),
                            firstDate: DateTime(1900),
                            lastDate: DateTime(2200),
                          );
                          if (date != null && context.mounted) {
                            update(
                              () =>
                                  due = date.toIso8601String().substring(0, 10),
                            );
                          }
                        },
                        child: Text('Due · $due'),
                      ),
                    if (payment) ...[
                      choices(
                        'Method',
                        ['Bank', 'Cash'],
                        method,
                        (v) => method = v,
                      ),
                      field('Payment reference', detail, (v) => detail = v),
                      const Text('Record a simulated payment only.'),
                    ],
                    if (error.isNotEmpty)
                      Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  child: const Text('Back'),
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

      if (newDoc) {
        setState(() {
          tab = 'Invoices';
          query = '';
        });
      }
    }
  }
}
