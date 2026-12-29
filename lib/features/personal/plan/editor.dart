import '../../../shared/widgets/fin_feedback.dart';

import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../finance/domain/money.dart';
import '../../../finance/domain/planning.dart';
import '../../../finance/domain/repositories.dart';
import '../../../finance/state/finance.dart';
import '../transaction_dialog.dart';
import 'policy_image.dart';

String localDate(DateTime date) => date.toLocal().toString().split(' ').first;
String amountInput(MonetaryAmount value) =>
    formatRupees(value).replaceAll(RegExp('[₹,]'), '');
String newId() => DateTime.now().microsecondsSinceEpoch.toString();

class Fields {
  final values = <String, String>{};
  final dates = <String, DateTime>{};
  Uint8List? image;
  String operator [](String label) => values[label]!.trim();
  MonetaryAmount money(String label) => parseAmount(this[label])!;

  Widget text(
    String label, {
    String initial = '',
    bool currency = false,
    bool optional = false,
    bool private = false,
  }) => TextFormField(
    key: ValueKey(label),
    initialValue: initial,
    obscureText: private,
    enableSuggestions: !private,
    autocorrect: !private,
    maxLength: currency ? null : 80,
    keyboardType: currency
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    decoration: InputDecoration(
      labelText: label,
      prefixText: currency ? '₹ ' : null,
      counterText: '',
      errorMaxLines: 2,
    ),
    validator: (v) => optional && v!.trim().isEmpty
        ? null
        : currency && parseAmount(v!) == null
        ? 'Enter a positive amount with up to two decimals'
        : v!.trim().isEmpty
        ? 'Required'
        : null,
    onSaved: (v) => values[label] = v!,
  );
  Widget amount(String label, [MonetaryAmount? value, bool optional = false]) =>
      text(
        label,
        currency: true,
        optional: optional,
        initial: value == null ? '' : amountInput(value),
      );
  Widget choice(String label, Iterable<String> items, {String? initial}) =>
      DropdownButtonFormField<String>(
        initialValue: initial ?? items.first,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final item in items)
            DropdownMenuItem(value: item, child: Text(accountName(item))),
        ],
        onChanged: (_) {},
        onSaved: (v) => values[label] = v!,
      );
  Widget date(String label, DateTime initial) {
    dates.putIfAbsent(label, () => DateUtils.dateOnly(initial.toLocal()));
    return StatefulBuilder(
      builder: (context, set) => OutlinedButton.icon(
        icon: const Icon(Icons.event_outlined),
        label: Text('$label · ${localDate(dates[label]!)}'),
        onPressed: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: dates[label],
            firstDate: DateTime(1900),
            lastDate: DateTime(2200),
          );
          if (context.mounted && picked != null) {
            set(() => dates[label] = picked);
          }
        },
      ),
    );
  }

  Widget attachment({bool product = false}) => StatefulBuilder(
    builder: (context, set) => OutlinedButton.icon(
      icon: const Icon(Icons.attach_file),
      label: Text(
        image == null
            ? (product
                  ? 'Attach product image · 2 MB max'
                  : 'Attach PNG or JPEG · 3 MB max')
            : 'Image attached · replace',
      ),
      onPressed: () async {
        try {
          final file = await openFile(
            acceptedTypeGroups: [
              XTypeGroup(
                label: product ? 'Product image' : 'Policy image',
                extensions: ['png', 'jpg', 'jpeg'],
                uniformTypeIdentifiers: ['public.png', 'public.jpeg'],
              ),
            ],
          );
          if (file == null) return;
          if (await file.length() > (product ? 2000000 : Policy.maxBytes)) {
            throw const FormatException();
          }
          final bytes = await file.readAsBytes();
          await validatePolicyImage(bytes);
          if (context.mounted) set(() => image = bytes);
        } catch (_) {
          if (context.mounted) {
            await showDialog<void>(
              context: context,
              animationStyle: finModalMotion(context),
              builder: (c) => AlertDialog(
                content: Text(
                  product
                      ? 'Choose a PNG or JPEG up to 2 MB and 10 megapixels.'
                      : 'Choose a valid PNG or JPEG up to 3 MB and 16 megapixels.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('OK'),
                  ),
                ],
              ),
            );
          }
        }
      },
    ),
  );
}

typedef SaveAction = Future<void> Function(FinanceRepository, Fields);

Future<bool> editRecord(
  BuildContext context,
  String title,
  List<Widget> Function(Fields) build,
  SaveAction save, {
  String action = 'Save',
  String? success,
}) async {
  final fields = Fields();
  final key = GlobalKey<FormState>();
  bool busy = false;
  String? error;
  final saved = await showDialog<bool>(
    context: context,
    animationStyle: finModalMotion(context),
    barrierDismissible: false,
    builder: (ctx) => Consumer(
      builder: (context, ref, _) => StatefulBuilder(
        builder: (context, set) {
          Future<void> submit() async {
            if (busy || !key.currentState!.validate()) return;
            key.currentState!.save();
            set(() {
              busy = true;
              error = null;
            });
            try {
              await ref
                  .read(transactionCommandsProvider)
                  .submit((repo) => save(repo, fields));
              if (context.mounted) Navigator.pop(context, true);
            } catch (e) {
              if (context.mounted) {
                set(() {
                  busy = false;
                  error = e is ArgumentError
                      ? e.message.toString()
                      : e is StateError
                      ? e.message
                      : 'Could not save. Check the details and retry.';
                });
              }
            }
          }

          return PopScope(
            canPop: !busy,
            child: AlertDialog(
              scrollable: true,
              insetPadding: const EdgeInsets.all(12),
              title: Text(title),
              content: SizedBox(
                width: 440,
                child: Form(
                  key: key,
                  child: AbsorbPointer(
                    absorbing: busy,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 14,
                      children: [
                        ...build(fields),
                        if (busy) const LinearProgressIndicator(),
                        if (error != null)
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              error!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(context, false),
                  child: const Text('Back'),
                ),
                FilledButton(
                  onPressed: busy ? null : submit,
                  child: Text(action),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
  if (saved == true && context.mounted && success != null) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(success)));
  }
  return saved == true;
}
