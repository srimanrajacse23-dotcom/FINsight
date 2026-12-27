import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../finance/data/intelligence.dart';
import '../../../finance/domain/money.dart';
import '../../../finance/state/intelligence.dart';
import '../../../shared/widgets/finsight_section_card.dart';
import '../reports.dart';

class Scenarios extends ConsumerStatefulWidget {
  const Scenarios({super.key});
  @override
  ConsumerState<Scenarios> createState() => _ScenariosState();
}

class _ScenariosState extends ConsumerState<Scenarios> {
  final input = TextEditingController();
  String kind = 'purchase';
  String? error;
  Scenario? result;
  final saved = <(String, Scenario)>[];
  bool busy = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> preview() async {
    final amount = parseAmount(input.text);
    if (amount == null) {
      setState(
        () => error = 'Enter a positive INR amount with up to two decimals.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
      result = null;
    });
    try {
      final answer = await ref
          .read(intelligenceProvider)
          .simulate(kind, amount);
      if (mounted) setState(() => result = answer);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not load the preview. Try again.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      FinsightSectionCard(
        title: 'What if?',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            const Text('Preview this month without changing your records.'),
            DropdownButtonFormField<String>(
              initialValue: kind,
              isExpanded: true,
              items: [
                for (final entry in const {
                  'purchase': 'One-time purchase',
                  'recurring': 'Recurring expense',
                  'commitment': 'New monthly commitment',
                  'savings': 'Savings contribution',
                  'income_gain': 'Income increase',
                  'income_loss': 'Income reduction',
                  'unexpected': 'Unexpected expense',
                }.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                      kind = v!;
                      result = null;
                    }),
            ),
            TextField(
              controller: input,
              enabled: !busy,
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '₹ ',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() => result = null),
              onSubmitted: (_) => preview(),
            ),
            FilledButton(
              onPressed: busy ? null : preview,
              child: const Text('Preview impact'),
            ),
            if (busy) const LinearProgressIndicator(),
            if (error != null) Text(error!),
          ],
        ),
      ),
      if (result case final scenario?) ...[
        Metrics(scenario.verdict, scenario.values, note: scenario.reason),
        OutlinedButton.icon(
          icon: const Icon(Icons.compare_arrows),
          onPressed: saved.length >= 3
              ? null
              : () => setState(
                  () => saved.add((
                    '${kind.replaceAll("_", " ")} · ₹${input.text}',
                    scenario,
                  )),
                ),
          label: const Text('Keep for comparison'),
        ),
      ],
      if (saved.isNotEmpty) ...[
        const Text('Alternatives · Each uses the same starting ledger.'),
        for (final (label, preview) in saved)
          Metrics(label, preview.values, note: preview.verdict),
        TextButton(
          onPressed: () => setState(saved.clear),
          child: const Text('Clear comparison'),
        ),
      ],
    ],
  );
}
