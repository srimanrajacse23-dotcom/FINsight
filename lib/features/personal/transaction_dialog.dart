import '../../finance/state/continuity.dart';
import '../../shared/widgets/fin_feedback.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_colors.dart';
import '../../auth/session.dart';
import '../../finance/domain/repositories.dart';
import '../../finance/domain/ledger.dart';
import '../../finance/domain/money.dart';
import '../../finance/domain/transactions.dart';
import '../../finance/domain/receipts.dart';
import '../../finance/state/finance.dart';
import '../../finance/state/receipts.dart';

String accountName(String id) => id[0].toUpperCase() + id.substring(1);
int _sequence = 0;

Future<bool> openTransaction(
  BuildContext context,
  FinancialSnapshot snapshot,
  TransactionType type, {
  Transaction? record,
  ReceiptDraft? receipt,
  TransactionDraft? draft,
  String? draftId,
}) async {
  final message = await showDialog<String>(
    context: context,
    animationStyle: finModalMotion(context),
    barrierDismissible: false,
    builder: (_) =>
        _TransactionDialog(type, record, snapshot, receipt, draft, draftId),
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
  return message != null;
}

class _TransactionDialog extends ConsumerStatefulWidget {
  const _TransactionDialog(
    this.type,
    this.record,
    this.snapshot,
    this.receipt,
    this.draft,
    this.draftId,
  );
  final TransactionDraft? draft;
  final String? draftId;
  final ReceiptDraft? receipt;
  final TransactionType type;
  final Transaction? record;
  final FinancialSnapshot snapshot;
  List<String> get accounts => snapshot.balances.keys.toList();
  @override
  ConsumerState<_TransactionDialog> createState() => _DialogState();
}

class _DialogState extends ConsumerState<_TransactionDialog> {
  final form = GlobalKey<FormState>();
  late final requestId =
      widget.draftId ??
      '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
  bool copying = false, custom = false, split = false;
  String customCategory = '', secondCategory = 'Other', secondAmount = '';
  Transaction? get row => copying ? null : widget.record;
  Transaction? get template => widget.record;
  late bool editing = row == null;
  bool busy = false;
  String? error;
  late String account =
      row?.accountId ?? widget.draft?.accountId ?? widget.accounts.first;
  late String category =
      row?.category ??
      widget.draft?.category ??
      widget.receipt?.category ??
      transactionCategories[widget.type]!.first;
  late DateTime date =
      row?.date.toLocal() ??
      widget.draft?.date ??
      widget.receipt?.day ??
      DateTime.now();
  String amount = '', description = '', merchant = '';

  bool get connectedExpense =>
      widget.type == TransactionType.expense &&
      (backendMode || widget.receipt != null);

  Future<void> suggest() async {
    form.currentState!.save();
    if (merchant.trim().isEmpty && description.trim().isEmpty) {
      setState(() => error = 'Enter a merchant or description first.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final label = await ref
          .read(receiptProvider)
          .suggest(merchant, description);
      if (mounted) {
        setState(() {
          if (label == 'Other') {
            error = 'No match found. Choose a category.';
          } else {
            category = label;
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Choose the category manually or retry.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirmDuplicate() async {
    final value = parseAmount(amount)!;
    final duplicate = connectedExpense
        ? await ref
              .read(receiptProvider)
              .duplicate(merchant, description, value, date)
        : widget.snapshot.recentTransactions.any(
            (t) =>
                t.type == widget.type &&
                t.accountId == account &&
                t.amount == value &&
                DateUtils.isSameDay(t.date.toLocal(), date) &&
                t.title.trim().toLowerCase() ==
                    description.trim().toLowerCase(),
          );
    if (!mounted || !duplicate) return !duplicate;
    return await showDialog<bool>(
          context: context,
          animationStyle: finModalMotion(context),
          builder: (c) => AlertDialog(
            scrollable: true,
            title: const Text('Possible duplicate'),
            content: Text(
              connectedExpense
                  ? 'An expense matches the amount, date and merchant or description. Record another?'
                  : 'A recent entry has the same account, date, amount and description. Record another?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Go back'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Record another'),
              ),
            ],
          ),
        ) ==
        true;
  }

  Future<void> save({bool reverse = false}) async {
    if (busy) return;
    if (reverse) {
      final confirmed = await showDialog<bool>(
        context: context,
        animationStyle: finModalMotion(context),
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
      if (!reverse && row == null && !await confirmDuplicate()) {
        if (mounted) setState(() => busy = false);
        return;
      }
      if (!mounted) return;
      await ref.read(transactionCommandsProvider).submit((repo) {
        if (reverse) return repo.reverse(row!);
        final draft = TransactionDraft(
          type: widget.type,
          amount: parseAmount(amount)!,
          accountId: account,
          category: custom ? customCategory : category,
          date: date,
          description: description,
          merchant: merchant,
        );
        if (split) {
          final second = parseAmount(secondAmount)!;
          if (second.minor >= draft.amount.minor ||
              draft.category == secondCategory) {
            throw StateError(
              'Choose two different categories and a second amount below the total.',
            );
          }
          return (repo as StatementRepository).splitExpense(
            draft,
            requestId,
            secondCategory,
            second,
          );
        }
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
              ? (row == null
                    ? e.message
                    : 'This record changed. Close and reopen it.')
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
        if (widget.receipt case final receipt?) ...[
          Text('Check every field before saving. ${receipt.reason}.'),
          if (receipt.day == null)
            const Text('Date missing or invalid. Today is selected.'),
          if (receipt.amount == null)
            const Text('No clear INR total found. Enter the amount.'),
        ],
        TextFormField(
          autofocus: row == null && widget.receipt == null,
          initialValue: switch (template?.amount ??
              widget.draft?.amount ??
              widget.receipt?.amount) {
            final value? => formatRupees(value).replaceAll(RegExp('[₹,]'), ''),
            null => '',
          },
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
          initialValue:
              template?.title ??
              widget.draft?.description ??
              widget.receipt?.merchant,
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
          initialValue:
              template?.merchant ??
              widget.draft?.merchant ??
              widget.receipt?.merchant,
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
          {
            ...transactionCategories[widget.type]!,
            category,
            if (backendMode)
              ...widget.snapshot.history
                  .where((t) => t.type == widget.type)
                  .map((t) => t.category),
          }.where((v) => v.isNotEmpty).toList(),
          (v) => category = v,
        ),
        if (connectedExpense && !custom)
          TextButton.icon(
            onPressed: busy ? null : suggest,
            icon: const Icon(Icons.auto_awesome_outlined),
            label: const Text('Suggest category'),
          ),
        if (backendMode) ...[
          if (custom)
            TextFormField(
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'Custom category'),
              validator: (s) => s!.trim().isEmpty ? 'Enter a category' : null,
              onSaved: (v) => customCategory = v!.trim(),
            ),
          TextButton(
            onPressed: () => setState(() => custom = !custom),
            child: Text(
              custom ? 'Use selected category' : 'Use a custom category',
            ),
          ),
          if (row == null && widget.type == TransactionType.expense)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Split between two categories'),
              value: split,
              onChanged: (v) => setState(() => split = v!),
            ),
          if (split) ...[
            const Text(
              'Two separate expense records will be saved together. The rest goes to the first category.',
            ),
            picker(
              'Second category',
              secondCategory,
              transactionCategories[TransactionType.expense]!,
              (v) => secondCategory = v,
            ),
            TextFormField(
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Second amount',
                prefixText: '₹ ',
              ),
              validator: (v) => parseAmount(v ?? '') == null
                  ? 'Enter a positive amount'
                  : null,
              onSaved: (v) => secondAmount = v!,
            ),
          ],
        ],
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
        widget.receipt != null
            ? 'Review receipt'
            : editing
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
              if (busy && ModalRoute.isCurrentOf(context) == true)
                const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(editing ? 'Cancel' : 'Close'),
        ),
        if (backendMode &&
            row == null &&
            !split &&
            !copying &&
            widget.draft == null &&
            widget.receipt == null)
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    if (!form.currentState!.validate()) return;
                    form.currentState!.save();
                    final state = ref.read(continuityProvider);
                    if (state == null) return;
                    final durable = await state.enqueue(
                      requestId,
                      TransactionDraft(
                        type: widget.type,
                        amount: parseAmount(amount)!,
                        accountId: account,
                        category: custom ? customCategory : category,
                        date: date,
                        description: description,
                        merchant: merchant,
                      ),
                    );
                    if (!context.mounted) return;
                    Navigator.pop(
                      context,
                      durable ? 'Draft saved on this device · Sync pending' : 'Draft queued · Keep this session open until synced',
                    );
                  },
            child: const Text('Save draft'),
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
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                      account = row!.accountId;
                      category = row!.category;
                      date = DateTime.now();
                      copying = true;
                      editing = true;
                    }),
              child: const Text('Copy as new'),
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
