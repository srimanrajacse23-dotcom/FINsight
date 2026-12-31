import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/api_client.dart';
import '../../auth/session.dart';
import '../../finance/data/household_repository.dart';
import '../../finance/domain/work.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/money.dart';

class HouseholdPage extends ConsumerStatefulWidget {
  const HouseholdPage({super.key, this.calendar = false});
  final bool calendar;
  @override
  ConsumerState<HouseholdPage> createState() => _HouseholdState();
}

class _HouseholdState extends ConsumerState<HouseholdPage> {
  late final repo = HouseholdRepository(ref.read(apiProvider));
  Json? data;
  String? error;
  bool busy = false;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    load();
    if (!widget.calendar) {
      timer = Timer.periodic(const Duration(seconds: 20), (_) {
        if (mounted &&
            ModalRoute.of(context)?.isCurrent == true &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          load(silent: true);
        }
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load({
    Future<Json> Function()? write,
    bool silent = false,
  }) async {
    if (busy) return;
    busy = true;
    if (!silent) {
      setState(() {
        error = null;
      });
    }
    try {
      if (write != null) await write();
      data = await repo.load(widget.calendar);
      error = null;
    } catch (e) {
      data = null;
      error = e is StateError
          ? e.message
          : 'Unable to refresh. Retry to check the latest records.';
    } finally {
      busy = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> edit(
    Json row,
    String action,
    String title,
    List<String> fields, {
    String? member,
    bool issue = false,
  }) async {
    if (busy) return;
    final month = data?['month'];
    final values = <String, String>{};
    final key = GlobalKey<FormState>();
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                issue
                    ? 'Private note only. No money moves and no one is contacted.'
                    : action == 'invite'
                    ? 'After acceptance this member can see this month’s entries and add expenses. Never include private account details.'
                    : action == 'join'
                    ? 'Your household alias and expenses will be visible to the group. Past entries remain after leaving.'
                    : 'This changes only the shared household budget. Existing entries remain when someone leaves.',
              ),
              for (final f in fields)
                TextFormField(
                  decoration: InputDecoration(labelText: f),
                  maxLength: f == 'Amount' ? 13 : 100,
                  keyboardType: f == 'Amount'
                      ? const TextInputType.numberWithOptions(decimal: true)
                      : TextInputType.text,
                  onChanged: (v) => values[f] = v.trim(),
                  validator: (v) => f == 'Amount'
                      ? (parseAmount(v?.trim() ?? '') == null
                            ? 'Enter a positive rupee amount'
                            : null)
                      : (v ?? '').trim().isEmpty
                      ? 'Required'
                      : null,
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
            onPressed: () {
              if (key.currentState!.validate()) Navigator.pop(c, true);
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    await load(
      write: () => issue
          ? repo.review(row, action, values['Note']!)
          : repo.edit(row, month, action, {
              if (member != null || values['Household ID'] != null)
                'member': member ?? values['Household ID'],
              if (values['Label'] != null) 'label': values['Label'],
              if (values['Amount'] != null)
                'amount': parseAmount(values['Amount']!)!.minor,
            }),
    );
  }

  Widget plan(Json p) {
    final active = p['active'] == true;
    final mine = p['mine'] == true;
    final limit = p['limit'] as int?;
    final spent = p['spent'] as int? ?? 0;
    final entries = (p['entries'] as List? ?? []).cast<Json>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(p['name'], style: Theme.of(context).textTheme.titleLarge),
            if (active && limit != null) ...[
              const SizedBox(height: 12),
              Text('${workMoney(spent)} of ${workMoney(limit)}'),
              LinearProgressIndicator(value: (spent / limit).clamp(0.0, 1.0)),
              Text(
                spent <= limit
                    ? '${workMoney(limit - spent)} left'
                    : '${workMoney(spent - limit)} over budget',
              ),
            ],
            Wrap(
              spacing: 8,
              children: [
                if (mine)
                  TextButton(
                    onPressed: () =>
                        edit(p, 'budget', 'Monthly limit', ['Amount']),
                    child: const Text('Set limit'),
                  ),
                if (mine && limit != null)
                  TextButton(
                    onPressed: () => edit(p, 'invite', 'Invite member', [
                      'Household ID',
                      'Label',
                    ]),
                    child: const Text('Invite'),
                  ),
                if (active && limit != null)
                  FilledButton.tonal(
                    onPressed: () => edit(p, 'expense', 'Share expense', [
                      'Label',
                      'Amount',
                    ]),
                    child: const Text('Add expense'),
                  ),
                if (!active)
                  FilledButton(
                    onPressed: () => edit(p, 'join', 'Join household?', []),
                    child: const Text('Accept'),
                  ),
                if (!mine)
                  TextButton(
                    onPressed: () => edit(
                      p,
                      'leave',
                      active ? 'Leave household?' : 'Decline invitation?',
                      [],
                    ),
                    child: Text(active ? 'Leave' : 'Decline'),
                  ),
              ],
            ),
            if (mine)
              for (final m in p['members'])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(m['label']),
                  subtitle: Text(m['accepted'] ? 'Member' : 'Invited'),
                  trailing: IconButton(
                    tooltip: 'Remove member',
                    icon: const Icon(Icons.person_remove_outlined),
                    onPressed: () => edit(
                      p,
                      'remove',
                      'Remove ${m["label"]}?',
                      [],
                      member: m['id'],
                    ),
                  ),
                ),
            if (entries.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('${entries.length} shared expenses'),
                children: [
                  for (final r in entries)
                    ListTile(
                      title: Text('${r["label"]} · ${workMoney(r["amount"])}'),
                      subtitle: Text('${r["by"]} · ${r["date"]}'),
                      trailing: r['canUndo']
                          ? IconButton(
                              tooltip: 'Undo latest expense',
                              onPressed: () =>
                                  edit(p, 'undo', 'Undo latest expense?', []),
                              icon: const Icon(Icons.undo),
                            )
                          : null,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> calendar(Json d) => [
    Text('Upcoming commitments', style: Theme.of(context).textTheme.titleLarge),
    const Text(
      'Totals include overdue amounts. Future cycles assume the current bill is paid on time. Overdue bills show one open cycle. Manage schedules in Plan.',
    ),
    for (final (i, n) in [7, 30, 90].indexed)
      ListTile(
        title: Text('Through day $n'),
        subtitle: Text(workMoney(d['totals'][i])),
      ),
    ExpansionTile(
      title: Text('Bill schedule · ${d["items"].length}'),
      children: [
        for (final r in d['items'])
          ListTile(
            title: Text('${r["name"]} · ${workMoney(r["amount"])}'),
            subtitle: Text(
              '${r["date"]} · ${r["days"] < 0
                  ? "Overdue"
                  : r["projected"]
                  ? "Projected"
                  : r["frequency"]}',
            ),
          ),
      ],
    ),
    const Divider(),
    Text('Payment reviews', style: Theme.of(context).textTheme.titleLarge),
    const Text(
      'Flag a successful receipt to open a private case. Reviews never issue refunds.',
    ),
    for (final r in d['cases'])
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${r["status"]} · ${r["date"]}'),
              SelectableText(r['id']),
              Text(r['note']),
              Wrap(
                children: [
                  for (final a in [
                    if (r['status'] == 'Flagged') 'review',
                    if (r['status'] == 'Resolved') 'reopen' else 'resolve',
                  ])
                    TextButton(
                      onPressed: () => edit(r, a, 'Update private case', [
                        'Note',
                      ], issue: true),
                      child: Text(
                        {
                          'review': 'Investigate',
                          'reopen': 'Reopen',
                          'resolve': 'Resolve',
                        }[a]!,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.calendar ? 'Bills & reviews' : 'Family budget'),
      actions: [
        IconButton(
          onPressed: busy ? null : () => load(),
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: RefreshIndicator(
            onRefresh: load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) ...[
                  Text(error!),
                  TextButton(
                    onPressed: () => load(),
                    child: const Text('Reload'),
                  ),
                ],
                if (data case final Json d) ...[
                  if (widget.calendar)
                    ...calendar(d)
                  else ...[
                    Text(
                      'Shared spending · ${d["month"]}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Text(
                      'Share your ID privately to receive an invitation. Personal transactions stay private. The limit carries forward each month.',
                    ),
                    SelectableText(d['id']),
                    for (final p in d['plans']) plan(p),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class CoachLab extends ConsumerStatefulWidget {
  const CoachLab(this.profile, {super.key});
  final ProfileType profile;
  @override
  ConsumerState<CoachLab> createState() => _Lab();
}

class _Lab extends ConsumerState<CoachLab> {
  final question = TextEditingController(text: 'Next month forecast'),
      extra = TextEditingController();
  int drop = 0;
  bool busy = false;
  Json? result;
  String? error;
  late final repo = HouseholdRepository(ref.read(apiProvider));
  @override
  void dispose() {
    question.dispose();
    extra.dispose();
    super.dispose();
  }

  Future<void> ask() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      result = null;
    });
    try {
      final cost = extra.text.isEmpty ? 0 : parseAmount(extra.text)?.minor;
      if (cost == null || question.text.trim().isEmpty) {
        throw StateError('Enter a question and a valid optional expense.');
      }
      result = await repo.ask(widget.profile, question.text.trim(), drop, cost);
    } catch (e) {
      error = e is StateError ? e.message : 'Coach unavailable. Please retry.';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Coach scenarios')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text(
            '${widget.profile.title} · What if?',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const Text(
            'The built-in model matches questions to your profile’s recorded figures. Keep private details out of your question. Estimates only.',
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final t in ['Forecast', 'Income', 'Spending', 'Balance'])
                ActionChip(
                  label: Text(t),
                  onPressed: busy
                      ? null
                      : () {
                          question.text = t == 'Balance' ? 'Net cash flow' : t;
                          ask();
                        },
                ),
            ],
          ),
          TextField(
            enabled: !busy,
            controller: question,
            maxLength: 100,
            onChanged: (_) => setState(() => result = null),
            decoration: const InputDecoration(labelText: 'Financial question'),
          ),
          Text('Income reduction · $drop%'),
          Slider(
            min: 0,
            max: 100,
            divisions: 20,
            value: drop.toDouble(),
            onChanged: busy
                ? null
                : (v) => setState(() {
                    drop = v.round();
                    result = null;
                  }),
          ),
          TextField(
            enabled: !busy,
            controller: extra,
            onChanged: (_) => setState(() => result = null),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Extra monthly expense (₹, optional)',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy ? null : ask,
            child: const Text('Ask Coach'),
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!),
          if (result case final Json d)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d['answer'],
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (d['estimate'] case final Json e) ...[
                      Text(
                        'Projected monthly net · ${workMoney(e["baseline"])}',
                      ),
                      Text('With changes · ${workMoney(e["net"])}'),
                      Text(
                        'Average income ${workMoney(e["income"])} · expenses ${workMoney(e["costs"])}',
                      ),
                    ],
                    for (final reason in d['evidence']) Text(reason),
                    const Divider(),
                    Text(d['action']),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
