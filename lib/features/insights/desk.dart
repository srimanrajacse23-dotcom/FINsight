import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/android_tools.dart';
import '../../auth/api_client.dart';
import '../../auth/session.dart';
import '../../finance/data/desk_repository.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/work.dart';
import '../business/print_stub.dart'
    if (dart.library.js_interop) '../business/print_web.dart';

const units = {
  'Milligrams',
  'People paying one extra paise',
  'Snowball months',
  'Avalanche months',
  'Full months covered',
  'Weeks required',
  'Break-even units',
  'Months',
  'Minutes',
  'Calendar days',
  'Extra hours',
  'Projected units',
  'Units to order',
};
String display(String label, int value) => label.endsWith('%')
    ? '${value ~/ 100}.${(value % 100).toString().padLeft(2, '0')}%'
    : units.contains(label)
    ? '$value'
    : workMoney(value);

Object? deskInput(String type, String raw) {
  final s = raw.trim();
  if (type == 'text' || type == 'date') return s.isEmpty ? null : s;
  if (type == 'count') {
    return RegExp(r'^\d{1,7}$').hasMatch(s) ? int.tryParse(s) : null;
  }
  if (!RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(s)) return null;
  final parts = s.split('.');
  final value =
      int.parse(parts.first) * 100 +
      (parts.length == 2 ? int.parse(parts.last.padRight(2, '0')) : 0);
  if (type == 'percent' && value > 10000) return null;
  return value;
}

String fieldText(Json field, dynamic value) {
  final label = field['label'];
  final formatted = switch (field['type']) {
    'percent' => '${value / 100}%',
    'amount' =>
      label == 'Foreign amount'
          ? (value / 100).toStringAsFixed(2)
          : workMoney(value),
    _ => value.toString(),
  };
  return '$label · $formatted';
}

class DeskLink extends StatelessWidget {
  const DeskLink(this.profile, {super.key});
  final ProfileType profile;
  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.fact_check_outlined),
    title: Text('${profile.title} worksheets'),
    subtitle: Text(switch (profile) {
      ProfileType.personal => 'Split bills, investments, debt and retirement',
      ProfileType.business => 'Payroll inputs, orders, cash runway and tax',
      ProfileType.freelancer =>
        'Contracts, retainers, quotes, currency and pipeline',
      ProfileType.merchant => 'Rewards, offers, store closing and reorders',
    }),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => _Desk(profile)),
    ),
  );
}

class _Desk extends ConsumerStatefulWidget {
  const _Desk(this.profile);
  final ProfileType profile;
  @override
  ConsumerState<_Desk> createState() => _DeskState();
}

class _DeskState extends ConsumerState<_Desk> {
  late final repo = DeskRepository(ref.read(apiProvider), widget.profile);
  late Future<Json> data = repo.read();
  String? selected;
  bool busy = false;
  void load() {
    final next = repo.read();
    setState(() {
      data = next;
    });
  }

  Future<void> save(
    Json d,
    String kind,
    String action, {
    String? key,
    List<Object>? values,
    Json? link,
  }) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await repo.save(
        d['version'],
        kind,
        action,
        key: key,
        values: values,
        link: link,
      );
      if (mounted) load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is StateError
                  ? e.message
                  : 'Refresh and check the record before retrying.',
            ),
          ),
        );
        load();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> add(Json d, String kind, List<Json> fields) async {
    final values = await showDialog<List<Object>>(
      context: context,
      builder: (_) => _Form(kind, fields),
    );
    if (!mounted || values == null) return;
    if (d['offline'] == true) {
      try {
        await repo.draft(kind, values, d['version']);
        if (mounted) load();
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Could not save this draft. Check device storage or refresh.',
              ),
            ),
          );
        }
      }
    } else {
      await save(d, kind, 'add', values: values);
    }
  }

  Future<void> delivery(Json d, Json row, String action) async {
    final result = await showDialog<List<Object>>(
      context: context,
      builder: (_) =>
          _Form(action == 'return' ? 'Return to supplier' : 'Record receipt', [
            {'label': 'Units', 'type': 'count'},
          ]),
    );
    if (result != null && mounted) {
      await save(
        d,
        row['kind'],
        action,
        key: row['id'],
        link: {'quantity': result.first},
      );
    }
  }

  Future<void> confirm(Json d, Json row, String action) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '${action[0].toUpperCase()}${action.substring(1)} this record?',
        ),
        content: Text(
          '${row["values"].first} · ${row["kind"]}\nThis changes the worksheet only.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (mounted && yes == true) {
      await save(d, row['kind'], action, key: row['id']);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${widget.profile.title} worksheets'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: busy ? null : load,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: FutureBuilder<Json>(
            future: data,
            builder: (context, s) {
              if (s.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (!s.hasData) {
                return Center(
                  child: TextButton(
                    onPressed: load,
                    child: const Text('Could not load worksheets · Retry'),
                  ),
                );
              }
              final d = s.requireData;
              final forms = d['forms'] as Json;
              final draft = d['draft'] as Json?;
              final kind = selected ?? draft?['kind'] ?? forms.keys.first;
              final fields = (forms[kind] as List).cast<Json>();
              final rows = (d['rows'] as List)
                  .cast<Json>()
                  .where((r) => r['kind'] == kind)
                  .toList();
              final offline = d['offline'] == true;
              final scenario = (d['scenarios'] as List? ?? []).contains(kind);
              final totals = <String, int>{};
              for (final r in rows) {
                if (scenario ||
                    [
                      'Declined',
                      'Lost',
                      'Paused',
                      'Cancelled',
                    ].contains(r['status'])) {
                  continue;
                }
                (r['metrics'] as Json).forEach((k, v) {
                  if (!{
                    'Annual cost per ₹1 lakh',
                    'Sale price',
                    'People paying one extra paise',
                    'Snowball months',
                    'Avalanche months',
                    'Full months covered',
                    'Weeks required',
                    'Break-even units',
                    'Months',
                  }.contains(k)) {
                    totals[k] = (totals[k] ?? 0) + (v as int);
                  }
                });
              }
              List<String> details(Json r) => [
                for (final (i, f) in fields.indexed)
                  fieldText(f, r['values'][i]),
                if (r['delivered'] != null)
                  'Received · ${r["delivered"]} of ${r["values"][1]} units',
                for (final x in r['deliveries'] ?? [])
                  '${x["at"].substring(0, 10)} · ${x["action"]} ${x["quantity"]} units',
                for (final e in (r['metrics'] as Json).entries)
                  '${e.key} · ${display(e.key, e.value)}',
              ];
              final lines = [
                for (final row in rows) ...[
                  '',
                  row['status'] as String,
                  ...details(row),
                ],
              ];
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final k in forms.keys)
                        ChoiceChip(
                          label: Text(k),
                          selected: k == kind,
                          onSelected: busy
                              ? null
                              : (_) => setState(() => selected = k),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (draft != null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Review 1 of ${d["queued"]} · ${draft["kind"]}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            for (final (i, f)
                                in (forms[draft['kind']] as List).indexed)
                              Text(fieldText(f, draft['values'][i])),
                            if (draft['version'] != d['version'])
                              const Text(
                                'Records changed since you saved this draft. Check for duplicates before adding it.',
                              ),
                            Wrap(
                              children: [
                                FilledButton(
                                  onPressed: busy || offline
                                      ? null
                                      : () => save(
                                          d,
                                          draft['kind'],
                                          'add',
                                          key: draft['key'],
                                          values: List<Object>.from(
                                            draft['values'],
                                          ),
                                        ),
                                  child: const Text('Add to latest records'),
                                ),
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () async {
                                          final ok = await showDialog<bool>(
                                            context: context,
                                            builder: (c) => AlertDialog(
                                              title: const Text(
                                                'Discard device draft?',
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(c),
                                                  child: const Text('Keep'),
                                                ),
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(c, true),
                                                  child: const Text('Discard'),
                                                ),
                                              ],
                                            ),
                                          );
                                          if (ok == true && mounted) {
                                            await repo.discard(draft['key']);
                                            if (mounted) load();
                                          }
                                        },
                                  child: const Text('Discard draft'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (offline)
                    const Text(
                      'Offline · Queue up to 20 drafts for this profile. Refresh when connected to review and add it. Signing out clears drafts.',
                    ),
                  Card(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            kind,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${rows.length} records · Review linked actions before confirming.',
                          ),
                          if (scenario)
                            Text(switch (kind) {
                              'Debt strategies' => 'Both plans cover interest first, then direct the balance to the smallest debt or highest APR. Fixed rates and no fees.',
                              'Retirement' || 'Recurring investment' => 'Monthly compounding, end-of-month deposits and annual inflation. Constant assumptions exclude fees and taxes.',
                              'Group split' => 'Divide equally including the payer. Allocate leftover paise to the first participants. Settlement is a record only.',
                              'Client risk' => 'Estimate cash flow after losing this client. Use only remaining monthly income.',
                              _ => 'Compare saved scenarios. Estimates leave your balances unchanged.',
                            }),
                          if (kind == 'Purchase approvals')
                            const Text(
                              'Receipts and returns track units only. Reconcile any supplier credits separately.',
                            ),
                          for (final e in totals.entries)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                '${e.key}   ${display(e.key, e.value)}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                          if (rows.any((r) => r['status'] == 'Pending'))
                            const Text('Totals include pending requests.'),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            children: [
                              FilledButton.icon(
                                onPressed:
                                    busy || (offline && d['queued'] >= 20)
                                    ? null
                                    : () => add(d, kind, fields),
                                icon: const Icon(Icons.add),
                                label: Text(
                                  offline ? 'Save offline draft' : 'Add record',
                                ),
                              ),
                              if (canPrint && rows.isNotEmpty)
                                IconButton(
                                  tooltip: 'Print / Save PDF',
                                  onPressed: () => printSheet(kind, lines),
                                  icon: const Icon(Icons.print_outlined),
                                ),
                              if (androidTools && rows.isNotEmpty)
                                IconButton(
                                  tooltip: 'Share worksheet',
                                  onPressed: () => deviceAction('share', {
                                    'content': [
                                      'FINsight simulation · $kind',
                                      ...lines,
                                    ].join('\n'),
                                  }),
                                  icon: const Icon(Icons.share_outlined),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (busy) const LinearProgressIndicator(),
                  for (final row in rows)
                    Card(
                      child: ExpansionTile(
                        key: ValueKey(row['id']),
                        title: Text(row['values'][0]),
                        subtitle: Text(
                          '${row["status"]} · ${details(row).last}',
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          12,
                        ),
                        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final line in details(row)) Text(line),
                          if (kind == 'Group split')
                            for (int n = 1; n <= row['values'][2]; n++)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  n == 1
                                      ? 'Participant 1 · payer'
                                      : 'Participant $n',
                                ),
                                subtitle: Text(
                                  workMoney(
                                    (row['values'][1] as int) ~/
                                            (row['values'][2] as int) +
                                        (n <=
                                                row['values'][1] %
                                                    row['values'][2]
                                            ? 1
                                            : 0),
                                  ),
                                ),
                                trailing:
                                    row['status'] == 'Settled' ||
                                        (row['paid'] as List? ?? []).contains(n)
                                    ? const Icon(
                                        Icons.check_circle_outline,
                                        semanticLabel: 'Settled',
                                      )
                                    : TextButton(
                                        onPressed: busy || offline
                                            ? null
                                            : () async {
                                                final confirmed =
                                                    await showDialog<bool>(
                                                      context: context,
                                                      builder: (ctx) => AlertDialog(
                                                        title: Text(
                                                          'Mark participant $n settled?',
                                                        ),
                                                        content: const Text(
                                                          'This records a share only. No money moves.',
                                                        ),
                                                        actions: [
                                                          TextButton(
                                                            onPressed: () =>
                                                                Navigator.pop(
                                                                  ctx,
                                                                ),
                                                            child: const Text(
                                                              'Cancel',
                                                            ),
                                                          ),
                                                          FilledButton(
                                                            onPressed: () =>
                                                                Navigator.pop(
                                                                  ctx,
                                                                  true,
                                                                ),
                                                            child: const Text(
                                                              'Confirm',
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    );
                                                if (confirmed == true &&
                                                    mounted) {
                                                  await save(
                                                    d,
                                                    kind,
                                                    'share',
                                                    key: row['id'],
                                                    link: {'quantity': n},
                                                  );
                                                }
                                              },
                                        child: const Text('Settle'),
                                      ),
                              ),

                          for (final e in (row['stages'] as Map? ?? {}).entries)
                            Text(
                              '${e.key} · ${e.value.toString().substring(0, 10)}',
                            ),
                          if (row['linkedAt'] != null)
                            Text(
                              'Linked on ${row["linkedAt"].toString().substring(0, 10)} · ${row["linked"]}',
                            ),
                          if (!offline &&
                              actionsByKind.containsKey(kind) &&
                              [
                                'Saved',
                                'Approved',
                                'Accepted',
                                'Won',
                              ].contains(row['status']))
                            FilledButton.tonal(
                              onPressed: busy
                                  ? null
                                  : () async {
                                      final result = await showDialog<Json>(
                                        context: context,
                                        builder: (_) => _LinkDialog(
                                          row,
                                          ((d['products'] as List?) ?? [])
                                              .cast<Json>(),
                                        ),
                                      );
                                      if (mounted && result != null) {
                                        await save(
                                          d,
                                          kind,
                                          'link',
                                          key: row['id'],
                                          link: result,
                                        );
                                      }
                                    },
                              child: Text(actionsByKind[kind]!),
                            ),
                          if (!offline)
                            Wrap(
                              children: [
                                for (final action in [
                                  if (row['status'] == 'Pending') ...[
                                    'approve',
                                    'decline',
                                  ],
                                  if (kind == 'Purchase approvals') ...[
                                    if (row['status'] == 'Linked') 'order',
                                    if ([
                                      'Ordered',
                                      'Partial',
                                    ].contains(row['status']))
                                      'receive',
                                    if ([
                                      'Received',
                                      'Partial',
                                    ].contains(row['status']))
                                      'return',
                                    if (row['status'] == 'Received') 'close',
                                  ],
                                  if ([
                                    'Contracts',
                                    'Pipeline',
                                  ].contains(kind)) ...[
                                    if (row['status'] == 'Saved') 'submit',
                                    if (row['status'] == 'Sent') ...[
                                      'accept',
                                      'cancel',
                                    ],
                                    if (row['status'] == 'Accepted') ...[
                                      'finish',
                                      'cancel',
                                    ],
                                  ],

                                  if (kind == 'Subscriptions') ...[
                                    if (row['status'] == 'Saved') ...[
                                      'pause',
                                      'cancel',
                                    ],
                                    if (row['status'] == 'Paused') ...[
                                      'resume',
                                      'cancel',
                                    ],
                                  ],
                                  'remove',
                                ])
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : () =>
                                              [
                                                'receive',
                                                'return',
                                              ].contains(action)
                                              ? delivery(d, row, action)
                                              : confirm(d, row, action),
                                    child: Text(
                                      '${action[0].toUpperCase()}${action.substring(1)}',
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _Form extends StatefulWidget {
  const _Form(this.title, this.fields);
  final String title;
  final List<Json> fields;
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  final key = GlobalKey<FormState>();
  late final controllers = [
    for (final _ in widget.fields) TextEditingController(),
  ];
  @override
  void dispose() {
    for (final c in controllers) {
      c.dispose();
    }
    super.dispose();
  }

  Object? value(int i) {
    final f = widget.fields[i];
    final text = controllers[i].text;
    return deskInput(
      f['type'],
      f['label'] == 'Currency' ? text.toUpperCase() : text,
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: Form(
      key: key,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, f) in widget.fields.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: TextFormField(
                controller: controllers[i],
                readOnly: f['type'] == 'date',
                keyboardType: f['type'] == 'text'
                    ? TextInputType.text
                    : const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: f['label'],
                  prefixText:
                      f['type'] == 'amount' && f['label'] != 'Foreign amount'
                      ? '₹ '
                      : null,
                  helperText: f['label'] == 'Currency'
                      ? 'USD, EUR, GBP, SGD, AUD, CAD, MYR, AED'
                      : null,
                  suffixIcon: f['type'] == 'date'
                      ? const Icon(Icons.calendar_today_outlined)
                      : null,
                ),
                validator: (_) =>
                    value(i) == null ? 'Check ${f["label"]}' : null,
                onTap: f['type'] != 'date'
                    ? null
                    : () async {
                        final day = await showDatePicker(
                          context: context,
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2200),
                        );
                        if (mounted && day != null) {
                          controllers[i].text = day.toIso8601String().substring(
                            0,
                            10,
                          );
                        }
                      },
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (key.currentState!.validate()) {
            Navigator.pop(context, [
              for (final i in controllers.asMap().keys) value(i)!,
            ]);
          }
        },
        child: const Text('Save'),
      ),
    ],
  );
}

const actionsByKind = {
  'Subscriptions': 'Create monthly bill',
  'Attendance': 'Create payroll payable',
  'Purchase approvals': 'Create purchase payable',
  'Tax worksheet': 'Create tax payable',
  'Pricing': 'Convert quote to project',
  'Pipeline': 'Convert opportunity to project',
  'Retainers': 'Create retainer project',
  'Contracts': 'Create balance project',
  'Foreign receipts': 'Record net receipt',
  'Promotions': 'Record promotional sale',
};

class _LinkDialog extends StatefulWidget {
  const _LinkDialog(this.row, this.products);
  final Json row;
  final List<Json> products;
  @override
  State<_LinkDialog> createState() => _LinkState();
}

class _LinkState extends State<_LinkDialog> {
  DateTime? due;
  String? product;
  int? units;
  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final k = row['kind'];
    final v = row['values'] as List;
    final m = row['metrics'] as Json;
    final name = actionsByKind[k]!;
    final project = name.endsWith('project');
    final needsDate = project || name.endsWith('payable');
    final sale = k == 'Promotions';
    final stock = widget.products.where((p) => p['id'] == product).firstOrNull;
    final amount = switch (k) {
      'Subscriptions' => v[1],
      'Attendance' => m['Gross pay'],
      'Tax worksheet' => m['Tax less credit'],
      'Purchase approvals' => m['Order total'],
      'Retainers' => m['Estimated bill'],
      'Pipeline' => m['Proposed'],
      'Contracts' => m['Balance due'],
      'Pricing' => m['Minimum quote'],
      'Foreign receipts' => m['Net after fees'],
      _ => m['Sale price'] * (units ?? 0),
    } as int;
    final valid =
        amount > 0 &&
        amount <= 999999999999 &&
        (!needsDate || due != null) &&
        (!(project || sale) || (units ?? 0) > 0 && units! <= 1000000) &&
        (!sale || stock != null && units! <= stock['units'] && units! <= v[4]);
    return AlertDialog(
      scrollable: true,
      title: Text(name),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(v.first),
          if (k == 'Subscriptions')
            Text('Monthly from ${v[2]} · No automatic payment'),
          if (k == 'Contracts')
            const Text('The project covers the outstanding balance only.'),
          if (needsDate)
            TextButton.icon(
              icon: const Icon(Icons.calendar_month_outlined),
              label: Text(
                due?.toString().split(' ').first ?? 'Choose due date',
              ),
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                  initialDate: due ?? DateTime.now(),
                );
                if (mounted && d != null) {
                  setState(() {
                    due = d;
                  });
                }
              },
            ),
          if (sale) ...[
            Text('Up to ${v[4]} units · ${workMoney(m["Sale price"])} each'),
            if (widget.products.isEmpty)
              const Text('No stock available. Add products first.')
            else
              DropdownButtonFormField<String>(
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Stock to deduct'),
                items: [
                  for (final p in widget.products)
                    DropdownMenuItem<String>(
                      value: p['id'],
                      child: Text('${p["name"]} · ${p["units"]} available'),
                    ),
                ],
                onChanged: (x) => setState(() {
                  product = x;
                }),
              ),
          ],
          if (project || sale)
            TextField(
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: sale ? 'Units sold' : 'Planned hours',
              ),
              onChanged: (s) => setState(() {
                units = deskInput('count', s) as int?;
              }),
            ),
          const SizedBox(height: 12),
          Text(
            workMoney(amount),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            sale || k == 'Foreign receipts'
                ? 'This records simulated income immediately. Removing the worksheet will not reverse it.'
                : 'Creates a linked planning record. No money moves. Removing the worksheet keeps the linked record.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: !valid
              ? null
              : () => Navigator.pop<Json>(context, {
                  if (needsDate) 'due': due.toString().split(' ').first,
                  if (project) 'hours': units,
                  if (sale) 'quantity': units,
                  if (sale) 'product': product,
                }),
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}
