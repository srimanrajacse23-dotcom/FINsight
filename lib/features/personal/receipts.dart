import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_colors.dart';
import '../../core/responsive/finsight_layout.dart';
import '../../finance/domain/ledger.dart';
import '../../finance/domain/money.dart';
import '../../finance/domain/receipts.dart';
import '../../finance/state/finance.dart';
import '../../finance/state/receipts.dart';
import '../../shared/components/finsight_backdrop.dart';
import '../../shared/widgets/financial_view.dart';
import '../../shared/widgets/finsight_section_card.dart';
import 'plan/policy_image.dart';
import 'transaction_dialog.dart';

class ReceiptScreen extends StatelessWidget {
  const ReceiptScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Receipts & review')),
    body: FinsightBackdrop(
      child: SafeArea(
        child: FinancialView(
          builder: (data, _) => SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: FinContentFrame(
              maxWidth: FinLayout.formMaxWidth,
              child: Column(
                spacing: 16,
                children: [_Scanner(data), _ReviewInbox(data)],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Scanner extends ConsumerStatefulWidget {
  const _Scanner(this.data);
  final FinancialSnapshot data;
  @override
  ConsumerState<_Scanner> createState() => _ScannerState();
}

class _ScannerState extends ConsumerState<_Scanner> {
  final text = TextEditingController();
  Uint8List? image;
  String? error;
  bool busy = false;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> pick() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'Receipt',
            extensions: ['png', 'jpg', 'jpeg'],
            uniformTypeIdentifiers: ['public.png', 'public.jpeg'],
          ),
        ],
      );
      if (file == null) return;
      if (await file.length() > ReceiptRepository.maxBytes) {
        throw const FormatException();
      }
      final bytes = await file.readAsBytes();
      await validatePolicyImage(bytes);
      if (mounted) {
        setState(() {
          image = bytes;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Choose a valid PNG or JPEG up to 2 MB and 10 megapixels.',
        );
      }
    }
  }

  Future<void> scan() async {
    if (busy) return;
    if (image == null && text.text.trim().isEmpty) {
      setState(() => error = 'Choose an image or paste the receipt text.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final draft = await ref
          .read(receiptProvider)
          .extract(image: image, text: image == null ? text.text.trim() : null);
      if (!mounted) return;
      final saved = await openTransaction(
        context,
        widget.data,
        TransactionType.expense,
        receipt: draft,
      );
      if (mounted && saved) {
        text.clear();
        setState(() => image = null);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is StateError
              ? e.message
              : 'Could not read this receipt. Retry or paste the text.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FinsightSectionCard(
    title: 'Add from a receipt',
    trailing: const Icon(
      Icons.document_scanner_outlined,
      color: AppColors.forest,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        const Text(
          'Use a sample INR receipt. FINsight processes it on the server and discards the original. Only expenses you confirm are saved.',
        ),
        if (image != null) ...[
          Image.memory(image!, height: 130, semanticLabel: 'Selected receipt'),
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () => setState(() {
                    image = null;
                    error = null;
                  }),
            icon: const Icon(Icons.close),
            label: const Text('Remove image'),
          ),
        ] else ...[
          OutlinedButton.icon(
            onPressed: busy ? null : pick,
            icon: const Icon(Icons.image_outlined),
            label: const Text('Choose receipt image'),
          ),
          const Text(
            'PNG or JPEG up to 2 MB and 10 megapixels',
            textAlign: TextAlign.center,
          ),
          TextField(
            controller: text,
            enabled: !busy,
            maxLength: 12000,
            maxLines: 5,
            minLines: 3,
            decoration: const InputDecoration(
              labelText: 'Or paste receipt text',
              alignLabelWithHint: true,
              hintText: 'Forest Cafe\n22/05/2025\nTotal INR 252.00',
              counterText: '',
            ),
          ),
        ],
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Text(
              error!,
              style: const TextStyle(color: AppColors.expense),
            ),
          ),
        if (busy && ModalRoute.isCurrentOf(context) == true)
          const LinearProgressIndicator(semanticsLabel: 'Reading receipt'),
        FilledButton(
          onPressed: busy ? null : scan,
          child: const Text('Review expense'),
        ),
      ],
    ),
  );
}

class _ReviewInbox extends ConsumerStatefulWidget {
  const _ReviewInbox(this.data);
  final FinancialSnapshot data;
  @override
  ConsumerState<_ReviewInbox> createState() => _InboxState();
}

class _InboxState extends ConsumerState<_ReviewInbox> {
  int page = 0;
  bool busy = false;

  Future<void> open(String id) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final entry = await ref.read(financeRepositoryProvider).transaction(id);
      if (mounted) {
        await openTransaction(context, widget.data, entry.type, record: entry);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open this expense. Refresh and retry.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = expenseReviewProvider(page);
    final result = ref.watch(provider);
    return FinsightSectionCard(
      title: 'Review inbox',
      trailing: IconButton(
        tooltip: 'Refresh expenses',
        onPressed: () => ref.invalidate(provider),
        icon: const Icon(Icons.refresh),
      ),
      child: result.when(
        loading: () => const LinearProgressIndicator(),
        error: (_, _) => TextButton(
          onPressed: () => ref.invalidate(provider),
          child: const Text('Could not load expenses. Retry'),
        ),
        data: (review) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (review.items.isEmpty)
              const Text('No flagged expenses on this page.')
            else
              const Text(
                'Check uncategorised expenses and possible repeats. Matching amounts at the same merchant on the same day can be legitimate.',
              ),
            if (busy && ModalRoute.isCurrentOf(context) == true)
              const LinearProgressIndicator(),
            for (final item in review.items) ...[
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${item.title} · ${formatRupees(item.amount)}'),
                subtitle: Text(
                  [
                    MaterialLocalizations.of(context)
                        .formatMediumDate(item.date),
                    item.category,
                    if (item.duplicate) 'Possible duplicate',
                  ].join(' · '),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: busy ? null : () => open(item.id),
              ),
            ],
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                if (page > 0)
                  TextButton(
                    onPressed: () => setState(() => page--),
                    child: const Text('Previous'),
                  ),
                if (review.more)
                  TextButton(
                    onPressed: () => setState(() => page++),
                    child: const Text('Next'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
