import '../../shared/widgets/fin_feedback.dart';
import 'widgets/overview.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/domain/ledger.dart';
import '../../finance/domain/money.dart';
import '../../finance/domain/repositories.dart';
import '../../finance/state/finance.dart';
import '../../finance/state/wallet.dart';
import '../planner/position.dart';
import 'account_setup.dart';
import 'plan/editor.dart';

class TransferBar extends ConsumerStatefulWidget {
  const TransferBar(this.data, {super.key});
  final FinancialSnapshot data;
  @override
  ConsumerState<TransferBar> createState() => _TransferBarState();
}

class _TransferBarState extends ConsumerState<TransferBar> {
  bool show = true;
  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final home = ref.watch(walletHomeProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                show
                    ? 'Ledger balance · ${formatRupees(data.totalBalance)}'
                    : 'Ledger balance hidden',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: show ? 'Hide balances' : 'Show balances',
              onPressed: () => setState(() => show = !show),
              icon: Icon(
                show
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            ),
          ],
        ),
        if (show)
          for (final a in data.balances.entries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () => Overview.account(
                context,
                data,
                data.accounts.firstWhere((item) => item.id == a.key),
              ),
              title: Text('${a.key} · ${formatRupees(a.value)}'),
              subtitle: Text('Updated ${home?.updates[a.key] ?? "…"}'),
              trailing: IconButton(
                tooltip: 'Reconcile ${a.key}',
                icon: const Icon(Icons.fact_check_outlined),
                onPressed: () => compareStatement(context, a.key),
              ),
            ),
        const SizedBox(height: 10),
        if (data.balances.length < 2) ...[
          const Text('Add another account to transfer between your accounts.'),
          const AddAccount(),
        ] else
          FilledButton.icon(
            icon: const Icon(Icons.swap_horiz),
            label: const Text('Transfer between accounts'),
            onPressed: () => showDialog<void>(
              context: context,
              animationStyle: finModalMotion(context),
              barrierDismissible: false,
              builder: (_) => _Move(data),
            ),
          ),
      ],
    );
  }
}

class _Move extends ConsumerStatefulWidget {
  const _Move(this.data);
  final FinancialSnapshot data;
  @override
  ConsumerState<_Move> createState() => _MoveState();
}

class _MoveState extends ConsumerState<_Move> {
  final fields = Fields();
  final form = GlobalKey<FormState>();
  bool reviewing = false, busy = false, done = false, attempted = false;
  String? error;
  final id = 'move-${newId()}';
  late DateTime date;
  void review() {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    final from = fields['From'];
    setState(() {
      error = from == fields['To']
          ? 'Choose two different accounts.'
          : fields.money('Amount').minor > widget.data.balances[from]!.minor
          ? 'Insufficient balance.'
          : null;
      reviewing = error == null;
      date = DateTime.now().toUtc();
    });
  }

  Future<void> send() async {
    if (busy) return;
    setState(() {
      busy = true;
      attempted = true;
      error = null;
    });
    try {
      await ref
          .read(transactionCommandsProvider)
          .submit(
            (repo) => (repo as StatementRepository).transfer(
              id,
              fields['From'],
              fields['To'],
              fields.money('Amount'),
              fields['Note'].isEmpty ? 'Own account transfer' : fields['Note'],
              date,
            ),
          );
      if (mounted) setState(() => done = true);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Transfer unconfirmed. Retry here with the same reference or check Track before starting again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = widget.data.balances.keys;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(
          done
              ? 'Transfer receipt'
              : reviewing
              ? 'Review transfer'
              : 'Between my accounts',
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            const Text('Simulation only · No real money moves'),
            if (!reviewing)
              Form(
                key: form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 12,
                  children: [
                    fields.choice('From', names),
                    fields.choice('To', names, initial: names.elementAt(1)),
                    fields.amount('Amount'),
                    fields.text('Note', optional: true),
                  ],
                ),
              )
            else ...[
              Text('${fields["From"]} → ${fields["To"]}'),
              Text(
                formatRupees(fields.money('Amount')),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              if (fields['Note'].isNotEmpty) Text(fields['Note']),
              Text(
                'Reference · $id\n${date.toLocal().toString().split(".").first}',
              ),
              Text(
                done
                    ? 'Posted · View in Track'
                    : 'Your total balance and spending stay the same.',
              ),
            ],
            if (error != null) Semantics(liveRegion: true, child: Text(error!)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: Text(
              done
                  ? 'Done'
                  : attempted
                  ? 'Close'
                  : 'Cancel',
            ),
          ),
          if (!done)
            FilledButton(
              onPressed: busy
                  ? null
                  : reviewing
                  ? send
                  : review,
              child: Text(
                busy
                    ? 'Saving…'
                    : attempted
                    ? 'Retry transfer'
                    : reviewing
                    ? 'Confirm simulation'
                    : 'Review transfer',
              ),
            ),
        ],
      ),
    );
  }
}
