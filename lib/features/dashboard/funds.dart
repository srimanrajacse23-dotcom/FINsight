import '../../shared/widgets/fin_motion.dart';
import '../../shared/widgets/fin_feedback.dart';

import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/domain/funds.dart';
import '../../finance/domain/money.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/statement.dart';
import '../../finance/domain/studio.dart';
import '../../finance/domain/work.dart';
import '../../finance/state/business.dart';
import '../../finance/state/centre.dart';
import '../../finance/state/funds.dart';
import '../../finance/state/studio.dart';
import '../../finance/state/work.dart';
import '../../shared/widgets/finsight_section_card.dart';

class FundsScreen extends ConsumerStatefulWidget {
  const FundsScreen(this.profile, {super.key});
  final ProfileType profile;
  @override
  ConsumerState<FundsScreen> createState() => _FundsState();
}

String decimal(int value) =>
    '${value ~/ 100}.${(value % 100).toString().padLeft(2, '0')}';

class _FundsState extends ConsumerState<FundsScreen> {
  ProfileType get p => widget.profile;
  String account = 'Main', query = '';
  int limit = 25;
  bool busy = false;
  List<Draft> rows = [];
  void refresh() {
    ref.invalidate(workProvider(p));
    ref.invalidate(workPageProvider);
    ref.invalidate(fundsProvider(p));
    ref.invalidate(centreProvider(p));
    ref.invalidate(searchProvider);
    if (p == ProfileType.business) {
      ref.invalidate(businessBooksProvider);
    } else {
      ref.invalidate(studioProvider(p));
    }
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await fn();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is StateError
                  ? e.message
                  : e is FormatException
                  ? e.message
                  : 'Check the file or connection and refresh before retrying.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> file(Funds data, bool csv) async {
    final x = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          label: csv ? 'Statement' : 'Receipt',
          extensions: csv ? ['csv'] : ['png', 'jpg', 'jpeg'],
          uniformTypeIdentifiers: csv
              ? ['public.comma-separated-values-text']
              : ['public.png', 'public.jpeg'],
        ),
      ],
    );
    if (x == null) return;
    if (await x.length() > (csv ? 131072 : 2000000)) {
      throw const FormatException('File is too large.');
    }
    final bytes = await x.readAsBytes();
    if (!mounted) return;
    if (csv) {
      final parsed = readStatement(utf8.decode(bytes), DateTime.now());
      setState(
        () => rows = [
          for (final r in parsed)
            (
              day: r.row.day,
              kind: r.row.kind,
              amount: r.row.amount,
              label: r.description,
              category: r.row.category,
              reference: r.reference,
            ),
        ],
      );
    } else {
      final draft = await ref.read(fundsRepository(p)).scan(bytes, data.today);
      if (mounted) await edit(data, 'expense', draft: draft);
    }
  }

  Future<void> edit(
    Funds data,
    String op, {
    Draft? draft,
    FundLine? existing,
    LimitLine? cap,
  }) async {
    final posting = op == 'income' || op == 'expense';
    String label = draft?.label ?? '',
        day = draft?.day ?? data.today,
        category =
            draft?.category ?? existing?.category ?? cap?.category ?? 'Other',
        value = draft != null && draft.amount > 0
            ? decimal(draft.amount)
            : cap != null
            ? decimal(cap.limit)
            : '';
    String? target =
        existing?.account ??
        data.accounts.keys.where((k) => k != account).firstOrNull;
    String? error;
    bool override = false;
    final title = switch (op) {
      'account' => 'New account',
      'transfer' => 'Internal transfer',
      'allocate' => 'Classify entry',
      'budget' => 'Monthly category budget',
      'reconcile' => 'Check closing balance',
      'income' => 'Record income',
      _ => 'Record expense',
    };
    final ok = await showDialog<bool>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (c) => StatefulBuilder(
        builder: (c, change) {
          final n = parseAmount(value)?.minor ?? 0;
          final row = (
            label: label.trim(),
            category: category.trim(),
            amount: n,
            day: day,
            kind: op,
            reference: draft?.reference,
          );
          final matches = posting ? data.possible(account, row) : <FundLine>[];
          return AlertDialog(
            scrollable: true,
            title: Text(title),
            content: SizedBox(
              width: 400,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (op == 'account')
                    const Text(
                      'Opening balances only affect account tracking. They are excluded from income and profit.',
                    )
                  else if (op == 'budget')
                    Text(
                      '${data.today.substring(0, 7)} · Across all accounts. Enter zero to remove the limit.',
                    )
                  else if (existing != null)
                    Text(existing.label)
                  else
                    Text('$account · ${workMoney(data.accounts[account]!)}'),
                  if (posting || op == 'account')
                    TextFormField(
                      initialValue: label,
                      decoration: InputDecoration(
                        labelText: posting ? 'Description' : 'Account name',
                      ),
                      onChanged: (v) => label = v,
                    ),
                  if (op == 'transfer' || op == 'allocate')
                    DropdownButtonFormField<String>(
                      initialValue: target,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: op == 'transfer' ? 'Destination' : 'Account',
                      ),
                      items: [
                        for (final a in data.accounts.keys)
                          if (op != 'transfer' || a != account)
                            DropdownMenuItem(value: a, child: Text(a)),
                      ],
                      onChanged: (v) => change(() => target = v),
                    ),
                  if (op != 'allocate')
                    TextFormField(
                      initialValue: value,
                      readOnly: draft?.reference != null,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: switch (op) {
                          'account' => 'Opening balance (INR)',
                          'reconcile' => 'Actual balance (INR)',
                          'budget' => 'Limit (INR)',
                          _ => 'Amount (INR)',
                        },
                      ),
                      onChanged: (v) => change(() {
                        value = v;
                        override = false;
                      }),
                    ),
                  if (op == 'transfer' && n > 0)
                    Text(
                      'Move ${workMoney(n)} from $account to $target. No external payment.',
                    ),
                  if (posting || op == 'budget' || op == 'allocate')
                    TextFormField(
                      initialValue: category,
                      readOnly: cap != null,
                      decoration: const InputDecoration(labelText: 'Category'),
                      onChanged: (v) => category = v,
                    ),
                  if (posting)
                    TextFormField(
                      initialValue: day,
                      readOnly: draft?.reference != null,
                      decoration: const InputDecoration(
                        labelText: 'Date · YYYY-MM-DD',
                      ),
                      onChanged: (v) => change(() {
                        day = v;
                        override = false;
                      }),
                    ),
                  if (posting)
                    const Text(
                      'Standalone entry. Settle existing invoices or sales in their workspace.',
                    ),
                  if (matches.isNotEmpty) ...[
                    const Text('Possible duplicates · same amount and date'),
                    for (final m in matches)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(m.label),
                        subtitle: Text(m.reference ?? m.category),
                        trailing:
                            draft?.reference != null && m.reference == null
                            ? TextButton(
                                onPressed: () {
                                  target = m.key;
                                  Navigator.pop(c, true);
                                },
                                child: const Text('Match'),
                              )
                            : null,
                      ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: override,
                      onChanged: (v) => change(() => override = v!),
                      title: const Text('This is a separate entry'),
                    ),
                  ],
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(color: Theme.of(c).colorScheme.error),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: matches.isNotEmpty && !override
                    ? null
                    : () {
                        try {
                          if (op != 'allocate') zeroAmount(value.trim());
                          if (((posting || op == 'transfer') && n == 0) ||
                              ((posting || op == 'account') &&
                                  label.trim().isEmpty) ||
                              category.trim().isEmpty ||
                              (posting &&
                                  (DateTime.tryParse(day)
                                              ?.toIso8601String()
                                              .split('T')
                                              .first !=
                                          day ||
                                      day.compareTo(data.today) > 0))) {
                            throw ArgumentError();
                          }
                          if (posting) target = null;
                          Navigator.pop(c, true);
                        } catch (_) {
                          change(
                            () => error = 'Check names, date and INR amount (up to two decimals).',
                          );
                        }
                      },
                child: Text(
                  posting
                      ? 'Post entry'
                      : op == 'transfer'
                      ? 'Confirm transfer'
                      : 'Save',
                ),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true || !mounted) return;
    final n = op == 'allocate' ? 0 : zeroAmount(value.trim());
    await ref
        .read(fundsRepository(p))
        .save(
          posting ? (target == null ? 'post' : 'match') : op,
          op == 'account'
              ? label.trim()
              : op == 'allocate'
              ? target!
              : account,
          target:
              existing?.key ?? (posting || op == 'transfer' ? target : null),
          amount: n,
          category: category.trim(),
          confirm: override,
          row: posting
              ? (
                  label: label.trim(),
                  category: category.trim(),
                  amount: n,
                  day: day,
                  kind: op,
                  reference: draft?.reference,
                )
              : null,
        );
    if (!mounted) return;
    if (op == 'account') account = label.trim();
    refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${p.title} finance'),
      actions: [
        IconButton(
          tooltip: 'Refresh accounts',
          onPressed: busy ? null : refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 730),
        child: ref
            .watch(fundsProvider(p))
            .when(
              skipLoadingOnRefresh: false,
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => TextButton(
                onPressed: refresh,
                child: const Text('Accounts unavailable · Retry'),
              ),
              data: (data) {
                final check = data.checks[account];
                final items = data.items
                    .where(
                      (i) =>
                          i.account == account &&
                          '${i.label} ${i.category} ${i.day} ${i.reference ?? ""}'
                              .toLowerCase()
                              .contains(query),
                    )
                    .toList();
                Widget button(String name, Future<void> Function() fn) =>
                    FilledButton.tonal(
                      onPressed: busy ? null : () => run(fn),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(64, 44),
                      ),
                      child: Text(name),
                    );
                Widget card(String title, List<Widget> children) =>
                    FinsightSectionCard(
                      title: title,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 10,
                        children: children,
                      ),
                    );
                return FinReveal(
                  destination: account,
                  distance: 6,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (busy && ModalRoute.isCurrentOf(context) == true)
                        const LinearProgressIndicator(),
                      card('Accounts · INR', [
                        Text(
                          'Total · ${workMoney(data.accounts.values.fold<int>(0, (a, b) => a + b))}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final e in data.accounts.entries)
                              ChoiceChip(
                                label: Text('${e.key} · ${workMoney(e.value)}'),
                                selected: account == e.key,
                                onSelected: busy || rows.isNotEmpty
                                    ? null
                                    : (_) => setState(() {
                                        account = e.key;
                                        limit = 25;
                                      }),
                              ),
                          ],
                        ),
                        const Text(
                          'Existing and linked activity starts in Main. Classify entries below to assign another account.',
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (rows.isEmpty)
                              button(
                                'New account',
                                () => edit(data, 'account'),
                              ),
                            if (data.accounts.length > 1)
                              button('Transfer', () => edit(data, 'transfer')),
                            button('Reconcile', () => edit(data, 'reconcile')),
                            button('Income', () => edit(data, 'income')),
                            button('Expense', () => edit(data, 'expense')),
                            button('Scan receipt', () => file(data, false)),
                            if (rows.isEmpty)
                              button('Import CSV', () => file(data, true)),
                          ],
                        ),
                        if (check != null)
                          Text(
                            'Last check · ${check.day} · Actual ${workMoney(check.counted)} · Difference ${workMoney(check.counted - check.expected)}',
                          ),
                        const ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: Text('Receipt and CSV formats'),
                          children: [
                            Text(
                              'PNG or JPEG up to 2 MB. CSV up to 100 rows and 128 KiB. Use income or expense, YYYY-MM-DD and INR. Copy this header',
                            ),
                            SelectableText(statementHeader),
                          ],
                        ),
                      ]),
                      if (rows.isNotEmpty)
                        card('Statement review · $account', [
                          const Text(
                            'Review each row to match or post it. Close this preview before switching accounts.',
                          ),
                          button(
                            'Close preview',
                            () async => setState(() => rows = []),
                          ),
                          for (final r in rows)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                '${r.label} · ${workMoney(r.amount)}',
                              ),
                              subtitle: Text(
                                '${r.day} · ${r.kind} · ${r.reference}',
                              ),
                              trailing: data.used(account, r)
                                  ? const Icon(
                                      Icons.check_circle,
                                      semanticLabel: 'Already linked',
                                    )
                                  : null,
                              onTap: busy || data.used(account, r)
                                  ? null
                                  : () =>
                                        run(() => edit(data, r.kind, draft: r)),
                            ),
                        ]),
                      card('Budgets · ${data.today.substring(0, 7)}', [
                        const Text(
                          'Monthly outflows across all accounts, including refunds. Select a category to update its limit.',
                        ),
                        for (final b in data.budgets)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(b.category),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${workMoney(b.spent)} spent${b.limit == 0 ? ' · No limit' : ' · ${workMoney((b.limit - b.spent).abs())} ${b.spent > b.limit ? "over" : "left"}'}',
                                ),
                                if (b.limit > 0)
                                  FinMeter(
                                    value: (b.spent / b.limit).clamp(0, 1),
                                    color: b.spent > b.limit
                                        ? Colors.red
                                        : null,
                                  ),
                              ],
                            ),
                            onTap: busy
                                ? null
                                : () => run(() => edit(data, 'budget', cap: b)),
                          ),
                        button('Set budget', () => edit(data, 'budget')),
                      ]),
                      if (data.transfers.isNotEmpty)
                        card('Internal transfers', [
                          for (final t in data.transfers)
                            Text(
                              '${t.day} · ${t.source} → ${t.destination} · ${workMoney(t.amount)}',
                            ),
                        ]),
                      card('$account activity', [
                        TextFormField(
                          initialValue: query,
                          decoration: const InputDecoration(
                            labelText: 'Search by name, date or category',
                          ),
                          onChanged: (v) =>
                              setState(() => query = v.toLowerCase()),
                        ),
                        if (items.isEmpty) const Text('No matching entries.'),
                        for (final i in items.take(limit))
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('${i.label} · ${workMoney(i.amount)}'),
                            subtitle: Text(
                              '${i.day} · ${i.category} · ${i.reference ?? "Classify"}',
                            ),
                            onTap: busy || i.reference != null
                                ? null
                                : () => run(
                                    () => edit(data, 'allocate', existing: i),
                                  ),
                          ),
                        if (items.length > limit)
                          TextButton(
                            onPressed: () => setState(() => limit += 25),
                            child: const Text('Show more'),
                          ),
                      ]),
                    ].expand((w) => [w, const SizedBox(height: 14)]).toList(),
                  ),
                );
              },
            ),
      ),
    ),
  );
}
