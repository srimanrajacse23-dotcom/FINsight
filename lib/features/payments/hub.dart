import '../../shared/widgets/fin_feedback.dart';
import '../../shared/widgets/fin_motion.dart';
import '../../app/theme/app_colors.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../payments/request_view.dart';

import '../../finance/data/wallet_repository.dart';
import '../../finance/domain/repositories.dart';
import '../../finance/domain/planning.dart';
import '../../finance/domain/work.dart';
import '../../finance/domain/money.dart';
import '../../finance/state/finance.dart';
import '../../finance/state/wallet.dart';
import '../personal/plan/editor.dart';
import 'scanner.dart';

typedef ReviewPayment = Future<void> Function(Payment payment);

void notify(BuildContext context, Object error) {
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error is StateError
              ? error.message
              : 'Could not load payment details. Try again.',
        ),
      ),
    );
  }
}

Future<void> receiveCode(
  BuildContext context,
  WidgetRef ref, {
  bool merchant = false,
}) async {
  final repo = ref.read(walletProvider);
  try {
    final home = await repo.home();
    if (!context.mounted) return;
    if (!merchant && home.keys.isEmpty) {
      throw StateError('Create an account first.');
    }
    late RequestCode result;
    String note = '';
    int? amount;
    final ok = await editRecord(
      context,
      merchant ? 'Merchant QR' : 'Receive by QR',
      (f) => [
        const Text(
          'FINsight simulation only. Anyone with your ID can verify your display name. Each QR can be paid once.',
        ),
        if (!merchant) f.choice('Receive into', home.keys.keys),
        f.amount('Requested amount (optional)', null, true),
        f.text(
          'Description',
          initial: merchant ? 'Merchant sale' : 'Payment request',
        ),
        f.choice('Valid for (hours)', ['1', '24', '168'], initial: '24'),
      ],
      (_, f) async {
        note = f['Description'];
        amount = f['Requested amount (optional)'].isEmpty
            ? null
            : f.money('Requested amount (optional)').minor;
        result = await repo.receive(
          merchant ? null : home.keys[f['Receive into']]!,
          amount,
          note,
          int.parse(f['Valid for (hours)']),
        );
      },
      action: 'Generate QR',
    );
    if (!ok || !context.mounted) return;
    await showDialog<void>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(merchant ? 'Merchant request' : 'Payment request'),
        content: SizedBox(
          width: 280,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Text(
                amount == null ? 'Payer chooses amount' : workMoney(amount!),
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              Text(note),
              RequestView(result.code),
              SelectableText(result.handle),
              Text('Expires ${result.expires}'),
              const Text('FINsight simulation only · No UPI'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  } catch (e) {
    if (context.mounted) notify(context, e);
  }
}

class PaymentHub extends ConsumerWidget {
  const PaymentHub(this.review, {super.key});
  final ReviewPayment review;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> open(String section, {String? code}) async {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => _Workspace(section, review, code),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final count = box.maxWidth >= 540
            ? 6
            : box.maxWidth < 300
            ? 2
            : 3;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, icon, action)
                in <(String, IconData, VoidCallback)>[
                  (
                    'Scan QR',
                    Icons.qr_code_scanner,
                    () async {
                      final code = await Navigator.push<String>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PaymentScanner(),
                        ),
                      );
                      if (context.mounted && code != null) {
                        await open('Pay anyone', code: code);
                      }
                    },
                  ),
                  ('Receive', Icons.qr_code, () => receiveCode(context, ref)),
                  (
                    'Pay anyone',
                    Icons.people_outline,
                    () => open('Pay anyone'),
                  ),
                  (
                    'Beneficiaries',
                    Icons.account_balance_outlined,
                    () => open('Beneficiaries'),
                  ),
                  (
                    'Bills & recharge',
                    Icons.phone_android,
                    () => open('Bills & recharge'),
                  ),
                  (
                    'Receipts',
                    Icons.receipt_long_outlined,
                    () => open('Receipts'),
                  ),
                ])
              SizedBox(
                width: (box.maxWidth - (count - 1) * 8) / count,
                child: FinPress(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: icon == Icons.qr_code_scanner
                          ? AppColors.forest
                          : Colors.white,
                      foregroundColor: icon == Icons.qr_code_scanner
                          ? Colors.white
                          : AppColors.forestDeep,
                      side: icon == Icons.qr_code_scanner
                          ? null
                          : const BorderSide(color: AppColors.border),
                      minimumSize: const Size(0, 82),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: action,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        Icon(
                          icon,
                          size: 24,
                          color: icon == Icons.qr_code_scanner
                              ? AppColors.goldSoft
                              : AppColors.forest,
                        ),
                        Text(label, textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Workspace extends ConsumerStatefulWidget {
  const _Workspace(this.section, this.review, this.code);
  final String section;
  final ReviewPayment review;
  final String? code;
  @override
  ConsumerState<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends ConsumerState<_Workspace> {
  late final input = TextEditingController(text: widget.code ?? '');
  String query = '', status = '';
  int page = 0;
  bool busy = false;
  bool scanned = false;
  late Future<HistoryPage> history;
  WalletRepository get repo => ref.read(walletProvider);
  @override
  void initState() {
    super.initState();
    if (widget.section == 'Receipts') history = repo.history('', '', 0);
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void load(int n) {
    setState(() {
      page = n;
      query = input.text.trim();
      history = repo.history(query, status, n);
    });
  }

  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await work();
    } catch (e) {
      if (mounted) notify(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pay(
    WalletHome h, {
    String? code,
    Payee? person,
    Offer? offer,
  }) async {
    final id = 'pay-${newId()}';
    Payment? payment;
    final bill = person == null && offer == null;
    final ok = await editRecord(
      context,
      bill
          ? 'Demo bill'
          : offer != null
          ? 'Demo recharge'
          : 'Pay ${person!.name}',
      (f) => [
        const Text('Simulation only · Use fictional details.'),
        if (person != null) ...[
          Text('${person.profile} · ${person.handle}'),
          if (person.note != null)
            Text(
              '${person.note}\nExpires ${person.expires}\nRequest ${person.reference}',
            ),
          if (person.amount != null) Text(workMoney(person.amount!)),
        ],
        if (offer != null) ...[
          Text('${offer.name} · ${workMoney(offer.amount)}\n${offer.detail}'),
          f.text('Mobile number'),
          f.choice('Operator', h.operators),
          f.choice('Service', ['Prepaid', 'Postpaid']),
        ],
        if (bill) ...[
          const Text(
            'Review creates a one-time bill. Cancelling payment leaves the bill in Plan.',
          ),
          f.choice('Demo provider', h.providers),
          f.text('Customer ID'),
          f.date('Due', DateTime.now()),
        ],
        f.choice('From account', h.keys.keys),
        if (offer == null && person?.amount == null) f.amount('Amount'),
        if (person != null && person.note == null)
          f.text('Payment note', initial: 'Payment'),
      ],
      (_, f) async {
        payment = await repo.review(
          h,
          id,
          f['From account'],
          offer?.amount ?? person?.amount ?? f.money('Amount').minor,
          code: code,
          note: f.values['Payment note']?.trim(),
          provider: f.values['Operator'] ?? f.values['Demo provider'],
          customer: (f.values['Mobile number'] ?? f.values['Customer ID'])
              ?.trim(),
          plan: offer?.name,
          service: f.values['Service'],
          due: f.dates['Due'],
        );
      },
      action: 'Review payment',
    );
    if (ok && mounted) {
      await widget.review(payment!);
      if (mounted) ref.invalidate(walletHomeProvider);
    }
  }

  Future<void> verify(WalletHome h, String code) async {
    final person = await repo.lookup(code);
    if (!mounted) return;
    final decision = await showDialog<String>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(person.name),
        content: Text(
          'Verified FINsight ${person.profile}\n${person.handle}\n${person.note ?? ""}\n${person.amount == null ? "Enter amount next" : workMoney(person.amount!)}\nSimulation only',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          if (!person.invoiceOnly)
            TextButton(
              onPressed: () => Navigator.pop(c, 'save'),
              child: const Text('Save beneficiary'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(c, 'pay'),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (decision == 'pay') {
      await pay(h, code: code, person: person);
    } else if (decision == 'save') {
      final ok = await editRecord(
        context,
        'Save beneficiary',
        (f) => [
          Text(person.handle),
          f.text('Contact name', initial: person.name),
        ],
        (_, f) => repo.contact(person.handle, f['Contact name'], 'save'),
      );
      if (ok && mounted) {
        input.clear();
        query = '';
        ref.invalidate(walletHomeProvider);
      }
    }
  }

  Widget people(WalletHome h) {
    if (widget.code != null && !scanned) {
      scanned = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) run(() => verify(h, widget.code!));
      });
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const Text(
          'Search saved contacts or verify a registered FINsight ID. Ask the recipient to share their ID from Receive. Bank transfers use simulated FINsight accounts only.',
        ),
        TextField(
          controller: input,
          decoration: const InputDecoration(
            labelText: 'Contact, FINsight ID or code',
          ),
          onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
        ),
        FilledButton(
          onPressed: () => run(() => verify(h, input.text.trim())),
          child: const Text('Verify ID or request'),
        ),
        if (query.isNotEmpty &&
            ![...h.contacts, ...h.recent, ...h.frequent].any(
              (p) => '${p.name} ${p.label} ${p.handle}'.toLowerCase().contains(
                query,
              ),
            ))
          const Text(
            'No saved match. Verify an exact FINsight ID to find a new recipient.',
          ),
        for (final group in [
          ('Favourites', h.contacts.where((p) => p.favourite)),
          ('Saved beneficiaries', h.contacts),
          ('Recent', h.recent),
          ('Frequently paid', h.frequent),
        ]) ...[
          Text(group.$1, style: Theme.of(context).textTheme.titleMedium),
          if (group.$2.isEmpty) const Text('No recipients yet.'),
          for (final p in group.$2.where(
            (p) => '${p.name} ${p.label} ${p.handle}'.toLowerCase().contains(
              query,
            ),
          ))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(child: Text(p.label.characters.first)),
              title: Text(p.label),
              subtitle: Text(
                '${p.handle}${p.count == 0 ? "" : " · ${p.count} payments"}',
              ),
              onTap: () => run(() => verify(h, p.handle)),
              trailing: p.count > 0
                  ? const Icon(Icons.chevron_right)
                  : PopupMenuButton<String>(
                      onSelected: (a) => run(() async {
                        await repo.contact(p.handle, p.label, a);
                        if (mounted) ref.invalidate(walletHomeProvider);
                      }),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: p.favourite ? 'save' : 'favourite',
                          child: Text(
                            p.favourite ? 'Unfavourite' : 'Favourite',
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'remove',
                          child: Text('Remove'),
                        ),
                      ],
                    ),
            ),
        ],
      ],
    );
  }

  Widget bills(WalletHome h) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 14,
    children: [
      FilledButton.icon(
        onPressed: () => run(() => pay(h)),
        icon: const Icon(Icons.receipt_long),
        label: const Text('Pay a demo bill'),
      ),
      Text(h.providers.join(' · ')),
      Text('Mobile recharge', style: Theme.of(context).textTheme.titleLarge),
      Text(
        'Demo plans for ${h.operators.join(", ")}. Select your operator manually. No service will be activated.',
      ),
      for (final o in h.offers)
        Card(
          child: ListTile(
            title: Text('${o.name} · ${workMoney(o.amount)}'),
            subtitle: Text(o.detail),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => run(() => pay(h, offer: o)),
          ),
        ),
    ],
  );
  Future<void> limits() async {
    final data = await repo.caps();
    if (!mounted) return;
    String value(int? v) =>
        v == null ? '' : '${v ~/ 100}.${(v % 100).toString().padLeft(2, '0')}';
    String single = value(data['single']), daily = value(data['daily']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final valid = [
            single,
            daily,
          ].every((v) => v.isEmpty || parseAmount(v) != null);
          return AlertDialog(
            scrollable: true,
            title: const Text('Payment limits'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Successful payments today · ${workMoney(data["spent"])}. Applies to payment confirmations across this workspace. Resets at midnight India time. Leave blank to remove a limit.',
                ),
                TextFormField(
                  initialValue: single,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Per payment · INR',
                  ),
                  onChanged: (v) => set(() => single = v.trim()),
                ),
                TextFormField(
                  initialValue: daily,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Per day · INR'),
                  onChanged: (v) => set(() => daily = v.trim()),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: valid ? () => Navigator.pop(c, true) : null,
                child: const Text('Save limits'),
              ),
            ],
          );
        },
      ),
    );
    if (ok == true && mounted) {
      await repo.post('limits', {
        'single': parseAmount(single)?.minor,
        'daily': parseAmount(daily)?.minor,
        'revision': data['revision'],
      });
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Payment limits updated')));
      }
    }
  }

  Future<void> details(Receipt item) async {
    final d = await repo.receipt(item.id);
    if (!mounted) return;
    final resume = await showDialog<bool>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text('Payment · ${d.status}'),
        content: SelectableText(
          '${workMoney(d.amount)}\n${d.name}\n${d.note}\nFrom ${d.account}\nReference · ${d.id}\n${d.reference ?? ""}\n${[...d.timeline, ...d.issues].join("\n")}\nSimulation only',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Close'),
          ),
          if (d.status == 'successful' && d.issues.length < 2)
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(
                d.issues.isEmpty ? 'Flag an issue' : 'Record resolution',
              ),
            ),
          if (d.status == 'pending')
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Review'),
            ),
        ],
      ),
    );
    if (resume == false && mounted) {
      String note = '';
      final save = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: Text(d.issues.isEmpty ? 'Flag an issue' : 'Record resolution'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'This saves a private review note. No refund is issued and nobody is contacted.',
              ),
              TextField(
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Review note'),
                onChanged: (v) => note = v.trim(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Save note'),
            ),
          ],
        ),
      );
      if (save == true && mounted) {
        if (note.isEmpty) throw StateError('Enter a review note');
        await repo.post('issue/${d.id}', {
          'version': d.issues.length,
          'note': note,
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Review saved to receipt')),
          );
        }
      }
    }
    if (resume == true && mounted) {
      final p = await (ref.read(
        financeRepositoryProvider,
      ) as PaymentHistoryRepository).paymentDetails(item.id);
      if (mounted && p.status == PaymentStatus.pending) await widget.review(p);
      if (mounted) load(0);
    }
  }

  Widget receipts() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      OutlinedButton.icon(
        onPressed: () => incoming(context, false),
        icon: const Icon(Icons.south_west),
        label: const Text('Received payments'),
      ),
      OutlinedButton.icon(
        onPressed: busy ? null : () => run(limits),
        icon: const Icon(Icons.tune),
        label: const Text('Payment limits'),
      ),
      TextField(
        controller: input,
        decoration: InputDecoration(
          labelText: 'Recipient, note or reference',
          suffixIcon: IconButton(
            tooltip: 'Search',
            icon: const Icon(Icons.search),
            onPressed: () => load(0),
          ),
        ),
        onSubmitted: (_) => load(0),
      ),
      DropdownButton<String>(
        value: status,
        isExpanded: true,
        items: [
          const DropdownMenuItem(value: '', child: Text('All statuses')),
          for (final v in PaymentStatus.values)
            DropdownMenuItem(value: v.name, child: Text(v.name)),
        ],
        onChanged: (v) {
          status = v!;
          load(0);
        },
      ),
      FutureBuilder<HistoryPage>(
        future: history,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          if (!s.hasData) {
            return TextButton(
              onPressed: () => load(page),
              child: const Text('Retry history'),
            );
          }
          final rows = s.requireData;
          return Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Previous',
                    onPressed: page == 0 ? null : () => load(page - 1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('Page ${page + 1}'),
                  IconButton(
                    tooltip: 'Next',
                    onPressed: rows.more ? () => load(page + 1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              if (rows.items.isEmpty) const Text('No payments match.'),
              for (final item in rows.items)
                ListTile(
                  title: Text('${item.name} · ${workMoney(item.amount)}'),
                  subtitle: Text('${item.status} · ${item.note}'),
                  onTap: () => run(() => details(item)),
                  trailing: const Icon(Icons.chevron_right),
                ),
            ],
          );
        },
      ),
    ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.section)),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              if (busy) const LinearProgressIndicator(),
              AbsorbPointer(
                absorbing: busy,
                child: widget.section == 'Receipts'
                    ? receipts()
                    : ref
                          .watch(walletHomeProvider)
                          .when(
                            loading: () => const LinearProgressIndicator(),
                            error: (_, _) => TextButton(
                              onPressed: () =>
                                  ref.invalidate(walletHomeProvider),
                              child: const Text('Retry payment options'),
                            ),
                            data: (h) => widget.section == 'Bills & recharge'
                                ? bills(h)
                                : people(h),
                          ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void incoming(BuildContext context, bool merchant) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => _Incoming(merchant)),
  );
}

class _Incoming extends ConsumerStatefulWidget {
  const _Incoming(this.merchant);
  final bool merchant;
  @override
  ConsumerState<_Incoming> createState() => _IncomingState();
}

class _IncomingState extends ConsumerState<_Incoming> {
  int page = 0;
  late Future<IncomingPage> rows = ref
      .read(walletProvider)
      .incoming(widget.merchant, page);
  void load(int next) => setState(() {
    page = next;
    rows = ref.read(walletProvider).incoming(widget.merchant, page);
  });
  @override
  Widget build(BuildContext context) {
    if (phoneDemo) {
      ref.listen(pulseProvider, (before, after) {
        if (before?.value?.count != after.value?.count && after.value != null) {
          load(0);
        }
      });
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Received payments'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              ref.invalidate(snapshotProvider);
              load(0);
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: FutureBuilder<IncomingPage>(
              future: rows,
              builder: (context, s) {
                if (s.connectionState != ConnectionState.done) {
                  return const CircularProgressIndicator();
                }
                if (!s.hasData) {
                  return TextButton(
                    onPressed: () => load(page),
                    child: const Text('Retry receipts'),
                  );
                }
                final data = s.requireData;
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      '${widget.merchant ? "Merchant" : "Personal"} · Simulated receipts',
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          tooltip: 'Previous',
                          onPressed: page == 0 ? null : () => load(page - 1),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Text('Page ${page + 1}'),
                        IconButton(
                          tooltip: 'Next',
                          onPressed: data.more ? () => load(page + 1) : null,
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                    if (data.rows.isEmpty)
                      const Text('No payments received yet.'),
                    for (final r in data.rows)
                      Card(
                        child: ListTile(
                          title: Text('+ ${workMoney(r.amount)}'),
                          subtitle: SelectableText(
                            '${r.date}\nReference · ${r.reference}\nEntry · ${r.entry}',
                          ),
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
}
