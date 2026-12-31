import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/api_client.dart';
import '../../auth/session.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/work.dart';
import 'desk.dart' show deskInput;

class TeamLink extends StatelessWidget {
  const TeamLink(this.profile, {super.key});
  final ProfileType profile;
  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.groups_outlined),
    title: const Text('Team access'),
    subtitle: Text(switch (profile) {
      ProfileType.business => 'Review leave and purchase requests',
      ProfileType.freelancer => 'Delegate project time entry',
      _ => 'Assign a cashier and track reward points',
    }),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => _Team(profile)),
    ),
  );
}

class _Team extends ConsumerStatefulWidget {
  const _Team(this.profile);
  final ProfileType profile;
  @override
  ConsumerState<_Team> createState() => _TeamState();
}

class _TeamState extends ConsumerState<_Team> {
  late final path = 'team/${widget.profile.name}';
  late final api = ref.read(apiProvider);
  late final owner = api.user!['id'];
  late Future<Json> data = api.call(path);
  bool busy = false;
  void refresh() {
    if (!mounted || owner != api.user?['id']) return;
    setState(() {
      data = api.call(path);
    });
  }

  Future<void> send(String action, Json body) async {
    if (busy || owner != api.user?['id']) return;
    setState(() {
      busy = true;
    });
    String message = 'Saved. Refresh the other phone to see changes.';
    try {
      await api.call('$path/$action', method: 'POST', body: body);
    } catch (e) {
      message = e is StateError
          ? e.message
          : 'Check the latest activity before retrying.';
    }
    if (!mounted) return;
    setState(() {
      busy = false;
    });
    refresh();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> confirm(
    String title,
    String detail,
    Json g,
    String uid,
    String action, {
    String? request,
  }) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(detail),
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
    if (yes == true && mounted) {
      await send('act', {
        'grant': g['id'],
        'owner': uid,
        'revision': g['revision'],
        'action': action,
        'request': ?request,
      });
    }
  }

  Future<void> form(Json data, [Json? assignment]) async {
    final body = await showDialog<Json>(
      context: context,
      builder: (_) => _TeamForm(widget.profile, data, assignment),
    );
    if (body != null && mounted) {
      await send(assignment == null ? 'grant' : 'act', body);
    }
  }

  Future<void> redeem(String alias, int balance, int version) async {
    int? points;
    String benefit = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          scrollable: true,
          title: Text('Redeem · $alias'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$balance points available. This logs a non-cash reward and deducts points. It does not change a receipt.',
              ),
              TextField(
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Points to use'),
                onChanged: (v) => update(() => points = int.tryParse(v)),
              ),
              TextField(
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Reward given'),
                onChanged: (v) => update(() => benefit = v.trim()),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed:
                  (points ?? 0) > 0 && points! <= balance && benefit.isNotEmpty
                  ? () => Navigator.pop(c, true)
                  : null,
              child: const Text('Redeem points'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      await send('redeem', {
        'customer': alias,
        'points': points,
        'version': version,
        'benefit': benefit,
      });
    }
  }

  Widget task(Json d, Json a) {
    final g = a['grant'] as Json;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${a["name"]} · ${g["label"]}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (widget.profile == ProfileType.business) ...[
              if ((a['pending'] as List).isEmpty)
                const Text('No requests awaiting review.'),
              for (final Json r in a['pending']) ...[
                const Divider(),
                Text('${r["kind"]} · ${r["name"]}'),
                Text(
                  r['total'] == null
                      ? r['details'].join(' – ')
                      : workMoney(r['total']),
                ),
                Wrap(
                  children: [
                    for (final action in ['Approve', 'Decline'])
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => confirm(
                                '$action request?',
                                '${r["name"]} · ${r["kind"]}. This records a decision only.',
                                g,
                                a['owner'],
                                action.toLowerCase(),
                                request: r['id'],
                              ),
                        child: Text(action),
                      ),
                  ],
                ),
              ],
            ] else ...[
              Text(g['product']),
              FilledButton.tonal(
                onPressed: busy ? null : () => form(d, a),
                child: Text(
                  widget.profile == ProfileType.merchant
                      ? (g['restock'] == true
                            ? 'Sale or stock receipt'
                            : 'Record sale')
                      : 'Log billable time',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Team access'),
      actions: [
        IconButton(
          onPressed: busy ? null : refresh,
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<Json>(
        future: data,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!s.hasData) {
            return Center(
              child: TextButton(
                onPressed: refresh,
                child: const Text('Could not load team · Retry'),
              ),
            );
          }
          final d = s.requireData;
          final rewards = d['rewards'] as Json;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                '${widget.profile.title} · ${d["role"]}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Text(
                'Share your teammate ID only with the owner assigning you work. Both accounts must be in the same workspace or simulation group.',
              ),
              SelectableText(d['member']),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: d['member']));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Teammate ID copied')),
                    );
                  }
                },
                icon: const Icon(Icons.copy),
                label: const Text('Copy my teammate ID'),
              ),
              if (busy) const LinearProgressIndicator(),
              Text(
                'Assigned to me',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if ((d['assignments'] as List).isEmpty)
                const Text(
                  'No assignments yet. Refresh after receiving access.',
                ),
              for (final Json a in d['assignments']) task(d, a),
              const SizedBox(height: 20),
              Text('My team', style: Theme.of(context).textTheme.titleMedium),
              for (final Json g in d['grants'])
                ListTile(
                  title: Text(g['label']),
                  subtitle: Text(
                    [
                      d['role'],
                      g['product'],
                      if (g['price'] != null) workMoney(g['price']),
                    ].whereType<String>().join(' · '),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.person_remove_outlined),
                    tooltip: 'Revoke access',
                    onPressed: busy
                        ? null
                        : () => confirm(
                            'Revoke access?',
                            g['label'],
                            g,
                            owner,
                            'revoke',
                          ),
                  ),
                ),
              FilledButton(
                onPressed: busy ? null : () => form(d),
                child: Text('Assign ${d["role"]}'),
              ),
              if (d['inventory'] != null) _Locations(d, busy, send),
              if ((d['outlets'] as Map? ?? {}).isNotEmpty)
                ExpansionTile(
                  title: const Text('Sales by location'),
                  subtitle: const Text('Delegated sales and stock receipts'),
                  children: [
                    for (final e in (d['outlets'] as Map).entries)
                      ListTile(
                        title: Text(e.key),
                        subtitle: Text(
                          '${workMoney(e.value["sales"])} · ${e.value["sold"]} sold · ${e.value["received"]} received',
                        ),
                      ),
                  ],
                ),
              if (rewards.isNotEmpty)
                ExpansionTile(
                  title: const Text('Customer rewards'),
                  children: [
                    for (final e in rewards.entries)
                      ListTile(
                        title: Text(e.key),
                        subtitle: Text(
                          customerSummary(e.value, d['customers']?[e.key]),
                        ),
                        trailing: TextButton(
                          onPressed: busy || e.value == 0
                              ? null
                              : () =>
                                    redeem(e.key, e.value, d['rewardVersion']),
                          child: const Text('Redeem'),
                        ),
                      ),
                  ],
                ),
              ExpansionTile(
                title: const Text('Team activity'),
                subtitle: const Text('Latest 100 events'),
                children: [
                  for (final Json e in d['events'])
                    ListTile(
                      title: Text('${e["title"]} · ${e["label"]}'),
                      subtitle: Text(
                        [
                          DateTime.parse(e['at'])
                              .toLocal()
                              .toString()
                              .substring(0, 16),
                          e['outlet'],
                          e['description'],
                          if (e['total'] != null) workMoney(e['total']),
                          if (e['customer'] != null)
                            '${e["customer"]} ${e["points"]} points',
                        ].whereType<String>().join(' · '),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _TeamForm extends StatefulWidget {
  const _TeamForm(this.profile, this.data, this.assignment);
  final ProfileType profile;
  final Json data;
  final Json? assignment;
  @override
  State<_TeamForm> createState() => _Form();
}

class _Form extends State<_TeamForm> {
  String member = '', label = '', customer = '';
  String? item;
  String outlet = '';
  bool restock = false;
  int? units, price, rate = 0;
  @override
  Widget build(BuildContext context) {
    final a = widget.assignment;
    final grant = a == null;
    final shop = widget.profile == ProfileType.merchant;
    final review = widget.profile == ProfileType.business;
    final choices = widget.data['choices'] as List;
    final g = a?['grant'] as Json?;
    final valid = grant
        ? member.isNotEmpty &&
              label.isNotEmpty &&
              (review || item != null) &&
              (!shop ||
                  ((price ?? 0) > 0 &&
                      rate != null &&
                      rate! >= 0 &&
                      rate! <= 100))
        : (units ?? 0) > 0 &&
              units! <= (shop ? 100 : 1440) &&
              (!shop || units! * g!['price'] <= 999999999999);
    Widget field(
      String name,
      ValueChanged<String> change, {
      bool numeric = false,
      int length = 100,
    }) => TextField(
      maxLength: length,
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(labelText: name, counterText: ''),
      onChanged: (v) => setState(() {
        change(v.trim());
      }),
    );
    return AlertDialog(
      scrollable: true,
      title: Text(
        grant
            ? 'Assign ${widget.data["role"]}'
            : shop
            ? (g!['restock'] == true ? 'Sale or stock receipt' : 'Record sale')
            : 'Log time',
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (grant) ...[
            Text(
              review
                  ? 'This person can view and decide pending purchase and leave requests. Only you can create a payable.'
                  : shop
                  ? 'Allow sales of one product at your price. The label identifies this store and cashier.'
                  : 'Allow billable time entries for one project.',
            ),
            field('Teammate ID', (v) => member = v, length: 90),
            field(
              shop ? 'Store and cashier' : 'Teammate label',
              (v) => label = v,
            ),
            if (!review)
              if (choices.isEmpty)
                Text(
                  shop ? 'Create a product first.' : 'Create a project first.',
                )
              else
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: shop ? 'Product' : 'Project',
                  ),
                  items: [
                    for (final Json p in choices)
                      DropdownMenuItem(
                        value: p['id'] as String,
                        child: Text(p['name']),
                      ),
                  ],
                  onChanged: (v) => setState(() {
                    item = v;
                  }),
                ),
            if (shop) ...[
              field('Location (optional)', (v) => outlet = v, length: 48),
              CheckboxListTile(
                title: const Text('Also allow stock receipts'),
                value: restock,
                onChanged: (v) => setState(() => restock = v == true),
              ),
              field(
                'Unit price in INR',
                (v) => price = deskInput('amount', v) as int?,
                numeric: true,
              ),
              field(
                'Points per ₹100 · 0–100',
                (v) => rate = v.isEmpty ? 0 : int.tryParse(v),
                numeric: true,
                length: 3,
              ),
            ],
          ] else ...[
            Text('${a["name"]} · ${g!["product"]}'),
            field(
              shop ? 'Units · 1–100' : 'Minutes today · 1–1440',
              (v) => units = deskInput('count', v) as int?,
              numeric: true,
              length: 4,
            ),
            if (shop) ...[
              if (g['restock'] == true)
                CheckboxListTile(
                  title: const Text('Receive stock instead of selling'),
                  value: restock,
                  onChanged: (v) => setState(() => restock = v == true),
                ),
              if (!restock && g['rate'] > 0)
                field('Customer alias (optional)', (v) => customer = v),
              Text(
                restock
                    ? 'Adds units to shared stock. No money moves.'
                    : 'Simulated sale · ${workMoney((units ?? 0) * (g["price"] as int))}. Stock is deducted immediately.',
              ),
            ],
          ],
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
              : () => Navigator.pop<Json>(
                  context,
                  grant
                      ? {
                          'member': member,
                          'label': label,
                          'item': ?item,
                          'price': ?price,
                          'rate': rate,
                          if (shop) 'restock': restock,
                          if (shop && outlet.isNotEmpty) 'outlet': outlet,
                        }
                      : {
                          'owner': a['owner'],
                          'grant': g!['id'],
                          'revision': g['revision'],
                          'action': shop
                              ? (restock ? 'restock' : 'sale')
                              : 'time',
                          'amount': units,
                          if (!restock && customer.isNotEmpty)
                            'customer': customer,
                        },
                ),
          child: Text(grant ? 'Grant access' : 'Confirm'),
        ),
      ],
    );
  }
}

String customerSummary(int points, Json? info) {
  if (info == null) return '$points pts';
  return '$points pts · ${info["tier"]}\n${info["visits"]} purchases · ${workMoney(info["spend"])}\nLast purchase ${info["last"]}';
}

class _Locations extends StatelessWidget {
  const _Locations(this.data, this.busy, this.send);
  final Json data;
  final bool busy;
  final Future<void> Function(String, Json) send;
  @override
  Widget build(BuildContext context) {
    final inv = data['inventory'] as Json;
    final bins = inv['bins'] as Json;
    final names = ['main', ...bins.keys];
    return ExpansionTile(
      title: const Text('Stock by location'),
      subtitle: Text('${names.length} locations · Transfer units'),
      children: [
        const Text(
          'Main holds available stock. A transfer to a new location reserves its units. Cashiers with that location name will use only its stock, including when empty. Unassigned locations use Main.',
        ),
        for (final Json product in data['choices'])
          ListTile(
            title: Text(product['name']),
            subtitle: Text(
              [
                for (final n in names)
                  '${n == "main" ? "Main" : n} · ${n == "main" ? inv["main"][product["id"]] : bins[n][product["id"]] ?? 0}',
              ].join('\n'),
            ),
            trailing: IconButton(
              tooltip: 'Transfer stock',
              icon: const Icon(Icons.swap_horiz),
              onPressed: busy
                  ? null
                  : () async {
                      String from = 'main', to = '';
                      int selection = 0;
                      int? units;
                      final result = await showDialog<Json>(
                        context: context,
                        builder: (ctx) => StatefulBuilder(
                          builder: (ctx, update) {
                            final available =
                                (from == 'main'
                                        ? inv['main'][product['id']]
                                        : bins[from][product['id']] ?? 0)
                                    as int;
                            final valid =
                                to.isNotEmpty &&
                                to != from &&
                                (units ?? 0) > 0 &&
                                units! <= available &&
                                units! <= 1000000;
                            return AlertDialog(
                              scrollable: true,
                              title: Text('Move ${product["name"]}'),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  DropdownButtonFormField<String>(
                                    initialValue: from,
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'From',
                                    ),
                                    items: [
                                      for (final n in names)
                                        DropdownMenuItem(
                                          value: n,
                                          child: Text(n),
                                        ),
                                    ],
                                    onChanged: (v) => update(() => from = v!),
                                  ),
                                  Text('$available available'),
                                  Wrap(
                                    children: [
                                      for (final n in names.where(
                                        (n) => n != from,
                                      ))
                                        ChoiceChip(
                                          label: Text(n),
                                          selected: to == n,
                                          onSelected: (_) => update(() {
                                            to = n;
                                            selection++;
                                          }),
                                        ),
                                    ],
                                  ),
                                  TextFormField(
                                    key: ValueKey(selection),
                                    initialValue: to,
                                    maxLength: 48,
                                    decoration: const InputDecoration(
                                      labelText: 'To location or new name',
                                    ),
                                    onFieldSubmitted: (v) => update(
                                      () => to = v.trim().toLowerCase(),
                                    ),
                                    onChanged: (v) => update(
                                      () => to = v.trim().toLowerCase(),
                                    ),
                                  ),
                                  TextField(
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Units',
                                    ),
                                    onChanged: (v) =>
                                        update(() => units = int.tryParse(v)),
                                  ),
                                ],
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: !valid
                                      ? null
                                      : () => Navigator.pop(ctx, {
                                          'source': from,
                                          'destination': to,
                                          'item': product['id'],
                                          'units': units,
                                          'expected':
                                              inv['main'][product['id']],
                                          'version': inv['version'],
                                        }),
                                  child: const Text('Move stock'),
                                ),
                              ],
                            );
                          },
                        ),
                      );
                      if (result != null && context.mounted) {
                        await send('transfer', result);
                      }
                    },
            ),
          ),
      ],
    );
  }
}
