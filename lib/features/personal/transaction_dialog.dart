import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_colors.dart';
import '../../finance/domain/ledger.dart';
import '../../finance/domain/money.dart';
import '../../finance/domain/transactions.dart';
import '../../finance/state/finance.dart';

String accountName(String id) => id[0].toUpperCase() + id.substring(1);
int _sequence = 0;

Future<void> openTransaction(
  BuildContext context,
  FinancialSnapshot snapshot,
  TransactionType type, {
  Transaction? record,
}) async {
  final message = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _TransactionDialog(type, record, snapshot.balances.keys.toList()),
  );
  if (context.mounted && message != null) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
          backgroundColor: AppColors.forestDeep,
        ),
      );
  }
}

class _TransactionDialog extends ConsumerStatefulWidget {
  const _TransactionDialog(this.type, this.record, this.accounts);
  final TransactionType type;
  final Transaction? record;
  final List<String> accounts;
  @override
  ConsumerState<_TransactionDialog> createState() => _DialogState();
}

class _DialogState extends ConsumerState<_TransactionDialog> {
  final form = GlobalKey<FormState>();
  final requestId = '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
  Transaction? get row => widget.record;
  late bool editing = row == null;
  bool busy = false;
  String? error;
  late String account = row?.accountId ?? widget.accounts.first;
  late String category =
      row?.category ?? transactionCategories[widget.type]!.first;
  late DateTime date = row?.date.toLocal() ?? DateTime.now();
  String amount = '', description = '', merchant = '';

  Future<void> save({bool reverse = false}) async {
    if (busy) return;
    if (reverse) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Reverse transaction?'),
          content: Text(
            'Remove “${row!.title}” (${formatRupees(row!.amount)}) from posted totals? The record stays in history. This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm reversal'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    } else {
      if (!form.currentState!.validate()) return;
      form.currentState!.save();
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref.read(transactionCommandsProvider).submit((repo) {
        if (reverse) return repo.reverse(row!);
        final draft = TransactionDraft(
          type: widget.type,
          amount: parseAmount(amount)!,
          accountId: account,
          category: category,
          date: date,
          description: description,
          merchant: merchant,
        );
        return row == null
            ? repo.create(draft, requestId: requestId)
            : repo.edit(row!, draft);
      });
      if (mounted) {
        Navigator.pop(
          context,
          reverse
              ? 'Transaction reversed'
              : row == null
              ? 'Transaction added'
              : 'Transaction updated',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is StateError
              ? 'This record changed. Close and reopen it.'
              : e is ArgumentError
              ? 'Check the fields and any linked refunds. No changes saved.'
              : 'Could not save. Please try again.';
        });
      }
    }
  }

  Future<void> chooseDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted && !DateUtils.isSameDay(picked, date)) {
      setState(
        () => date = DateUtils.isSameDay(picked, DateTime.now())
            ? DateTime.now()
            : picked,
      );
    }
  }

  Widget picker(
    String label,
    String value,
    List<String> options,
    ValueChanged<String> onChange,
  ) => DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final option in options)
        DropdownMenuItem(value: option, child: Text(accountName(option))),
    ],
    onChanged: (v) => onChange(v!),
  );

  Widget fields() => Form(
    key: form,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 14,
      children: [
        TextFormField(
          autofocus: row == null,
          initialValue: row == null
              ? ''
              : formatRupees(row!.amount).replaceAll(RegExp('[₹,]'), ''),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Amount',
            prefixText: '₹ ',
            hintText: '0.00',
            errorMaxLines: 2,
          ),
          validator: (v) => parseAmount(v ?? '') == null
              ? 'Enter a positive amount, up to 10 digits and 2 decimals.'
              : null,
          onSaved: (v) => amount = v!,
        ),
        TextFormField(
          initialValue: row?.title,
          textInputAction: TextInputAction.next,
          maxLength: 100,
          decoration: const InputDecoration(
            labelText: 'Description',
            counterText: '',
            hintText: 'What was this for?',
          ),
          validator: (v) => v!.trim().isEmpty ? 'Enter a description' : null,
          onSaved: (v) => description = v!,
        ),
        TextFormField(
          initialValue: row?.merchant,
          maxLength: 80,
          decoration: const InputDecoration(
            labelText: 'Merchant or payer (optional)',
            counterText: '',
          ),
          onSaved: (v) => merchant = v!,
        ),
        picker('Account', account, widget.accounts, (v) => account = v),
        picker(
          'Category',
          category,
          transactionCategories[widget.type]!,
          (v) => category = v,
        ),
        OutlinedButton.icon(
          onPressed: chooseDate,
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          label: Text(MaterialLocalizations.of(context).formatMediumDate(date)),
        ),
      ],
    ),
  );

  Widget details(Transaction t) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 10,
    children: [
      Text(t.title, style: Theme.of(context).textTheme.titleLarge),
      Text(
        formatRupees(t.amount),
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      Text('${accountName(t.type.name)} · ${accountName(t.status.name)}'),
      Text(
        'Account · ${accountName(t.accountId)}${t.destinationId == null ? '' : ' → ${accountName(t.destinationId!)}'}',
      ),
      Text('Category · ${t.category}'),
      if (t.merchant.isNotEmpty) Text('Merchant or payer · ${t.merchant}'),
      Text(MaterialLocalizations.of(context).formatFullDate(date)),
      Text('Reference · ${t.id}', style: Theme.of(context).textTheme.bodySmall),
    ],
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      insetPadding: const EdgeInsets.all(14),
      scrollable: true,
      title: Text(
        editing
            ? '${row == null ? 'Add' : 'Edit'} ${widget.type.name}'
            : 'Transaction details',
      ),
      content: SizedBox(
        width: 420,
        child: AbsorbPointer(
          absorbing: busy,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (editing) fields() else details(row!),
              if (error != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error!,
                    style: const TextStyle(color: AppColors.expense),
                  ),
                ),
              if (busy) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(editing ? 'Cancel' : 'Close'),
        ),
        if (editing)
          FilledButton(
            onPressed: busy ? null : () => save(),
            child: Text(row == null ? 'Save transaction' : 'Save changes'),
          )
        else ...[
          if (row!.status == TransactionStatus.posted)
            TextButton(
              onPressed: busy ? null : () => save(reverse: true),
              child: const Text(
                'Reverse',
                style: TextStyle(color: AppColors.expense),
              ),
            ),
          if (row!.editable)
            FilledButton(
              onPressed: busy ? null : () => setState(() => editing = true),
              child: const Text('Edit'),
            ),
        ],
      ],
    ),
  );
}
