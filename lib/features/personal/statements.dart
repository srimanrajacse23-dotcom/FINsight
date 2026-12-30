import '../../shared/widgets/fin_feedback.dart';

import 'dart:convert';

import '../../app/android_tools.dart';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/domain/statement.dart';
import '../../finance/domain/ledger.dart';
import '../../finance/domain/work.dart';
import '../../finance/domain/repositories.dart';
import '../../finance/state/finance.dart';
import '../../finance/data/intelligence.dart';
import '../../finance/state/intelligence.dart';
import 'print_stub.dart' if (dart.library.js_interop) 'print_web.dart';

String totals(List<StatementRow> rows) {
  var income = 0, expenses = 0;
  for (final row in rows) {
    if (row.kind == 'income') {
      income += row.amount;
    } else {
      expenses += row.kind == 'refund' ? -row.amount : row.amount;
    }
  }
  return '${rows.length} ${rows.length == 1 ? 'entry' : 'entries'} · Income ${workMoney(income)} · Net expenses ${workMoney(expenses)} · Net ${workMoney(income - expenses)}';
}

class ExportButton extends ConsumerStatefulWidget {
  const ExportButton(this.report, {this.category, super.key});
  final Report report;
  final String? category;
  @override
  ConsumerState<ExportButton> createState() => _ExportState();
}

class _ExportState extends ConsumerState<ExportButton> {
  bool busy = false;
  Future<void> prepare() async {
    final report = widget.report;
    final category = widget.category;
    final label = '${report.range} · ${category ?? "All categories"}';
    setState(() => busy = true);
    try {
      final rows = await ref
          .read(intelligenceProvider)
          .export(report.dates, category);
      if (!mounted) return;
      final summary = totals(rows);
      await showDialog<void>(
        context: context,
        animationStyle: finModalMotion(context),
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: const Text('Export personal report'),
          content: Text(
            '$label\n\n$summary\n\nIncludes merchant names. Keep your copy private.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            if (kIsWeb || androidTools)
              OutlinedButton(
                onPressed: () {
                  try {
                    printStatement(label, summary, rows);
                  } catch (_) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Allow a print window and retry.'),
                      ),
                    );
                  }
                },
                child: const Text('Print / Save PDF'),
              ),
            FilledButton(
              onPressed: () async {
                try {
                  final name =
                      'FINsight-${report.dates.start}-${report.dates.end}.csv';
                  if (androidTools) {
                    if (await saveFile(
                          name,
                          'text/csv',
                          '\ufeff${exportCsv(rows)}',
                        ) &&
                        ctx.mounted) {
                      Navigator.pop(ctx);
                    }
                    return;
                  }
                  final path = kIsWeb
                      ? name
                      : (await getSaveLocation(suggestedName: name))?.path;
                  if (path == null) return;
                  await XFile.fromData(
                    utf8.encode('\ufeff${exportCsv(rows)}'),
                    mimeType: 'text/csv',
                    name: name,
                  ).saveTo(path);
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (_) {
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Could not save the file. Try a different location.',
                        ),
                      ),
                    );
                  }
                }
              },
              child: const Text('Save CSV'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is StateError ? e.message : 'Unable to prepare export.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!androidTools &&
        !kIsWeb &&
        [
          TargetPlatform.android,
          TargetPlatform.iOS,
        ].contains(defaultTargetPlatform)) {
      return const SizedBox.shrink();
    }
    return OutlinedButton.icon(
      icon: const Icon(Icons.download_outlined),
      onPressed: busy ? null : prepare,
      label: Text(busy ? 'Preparing…' : 'Export report'),
    );
  }
}

class ImportButton extends ConsumerStatefulWidget {
  const ImportButton(this.data, {super.key});
  final FinancialSnapshot data;
  @override
  ConsumerState<ImportButton> createState() => _ImportState();
}

class _ImportState extends ConsumerState<ImportButton> {
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Import statement CSV',
    icon: const Icon(Icons.upload_file),
    onPressed: () async {
      final accounts = widget.data.balances.keys;
      var account = accounts.first;
      var busy = false;
      String? error;
      List<ImportLine>? lines;
      await showDialog<void>(
        context: context,
        animationStyle: finModalMotion(context),
        barrierDismissible: false,
        builder: (dialog) => StatefulBuilder(
          builder: (context, set) {
            Future<void> run(bool save) async {
              set(() {
                busy = true;
                error = null;
              });
              try {
                if (!save) {
                  final file = await openFile(
                    acceptedTypeGroups: [
                      const XTypeGroup(
                        label: 'CSV',
                        extensions: ['csv'],
                        uniformTypeIdentifiers: [
                          'public.comma-separated-values-text',
                        ],
                      ),
                    ],
                  );
                  if (file == null) return;
                  if (await file.length() > 128 * 1024) {
                    throw const FormatException('Maximum file size is 128 KB.');
                  }
                  lines = readStatement(
                    await file.readAsString(),
                    DateTime.now(),
                  );
                } else {
                  final rows = lines!;
                  await ref
                      .read(transactionCommandsProvider)
                      .submit(
                        (repo) => (repo as StatementRepository).importRows(
                          account,
                          rows,
                        ),
                      );
                  if (dialog.mounted) Navigator.pop(dialog);
                  if (mounted) {
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Statement reconciled. Matching references were not posted twice.',
                        ),
                      ),
                    );
                  }
                }
              } catch (e) {
                error = e is FormatException
                    ? e.message
                    : e is StateError
                    ? e.message
                    : 'Could not process this file.';
              } finally {
                if (context.mounted) set(() => busy = false);
              }
            }

            return PopScope(
              canPop: !busy,
              child: AlertDialog(
                scrollable: true,
                title: const Text('Import statement'),
                content: SizedBox(
                  width: 460,
                  child: AbsorbPointer(
                    absorbing: busy,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 12,
                      children: [
                        const Text(
                          'Use synthetic CSV only. Use stable bank references, YYYY-MM-DD dates and income or expense with positive INR amounts. Up to 100 rows.',
                        ),
                        const SelectableText(
                          '$statementHeader\nref_1,2026-01-01,expense,45.50,Lunch,Food,Cafe',
                        ),
                        DropdownButton<String>(
                          isExpanded: true,
                          value: account,
                          items: [
                            for (final a in accounts)
                              DropdownMenuItem(value: a, child: Text(a)),
                          ],
                          onChanged: (v) => set(() => account = v!),
                        ),
                        OutlinedButton(
                          onPressed: () {
                            lines = null;
                            run(false);
                          },
                          child: const Text('Choose CSV'),
                        ),
                        if (busy) const LinearProgressIndicator(),
                        if (error != null)
                          Text(
                            error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        if (lines != null) ...[
                          Text(totals(lines!.map((e) => e.row).toList())),
                          const Text(
                            'Matching references are reused. A changed reference can create a new entry.',
                          ),
                          for (final l in lines!)
                            Text(
                              '${l.row.day} · ${l.description} · ${l.row.kind} ${workMoney(l.row.amount)} · ${l.row.category} · ${l.row.merchant}',
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: busy ? null : () => Navigator.pop(dialog),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: busy || lines == null ? null : () => run(true),
                    child: const Text('Confirm import'),
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
  );
}
