import 'package:flutter/material.dart';

import '../../finance/domain/money.dart';
import '../../finance/domain/tools.dart';
import '../../finance/domain/work.dart';
import '../../shared/widgets/dashboard_design.dart';

class LoanPlanner extends StatefulWidget {
  const LoanPlanner({super.key});
  @override
  State<LoanPlanner> createState() => _LoanState();
}

class _LoanState extends State<LoanPlanner> {
  final inputs = ['', '', '', ''];
  @override
  Widget build(BuildContext context) {
    final principal = parseAmount(inputs[0])?.minor;
    final rate = RegExp(r'^0(?:\.0{1,2})?$').hasMatch(inputs[1])
        ? 0
        : parseAmount(inputs[1])?.minor;
    final months = int.tryParse(inputs[2], radix: 10);
    final extra = inputs[3].isEmpty ? 0 : parseAmount(inputs[3])?.minor;
    final valid =
        principal != null &&
        rate != null &&
        rate <= 10000 &&
        months != null &&
        months > 0 &&
        months <= 480 &&
        extra != null;
    final rows = valid
        ? amortise(principal, rate, months, extra: extra)
        : <Instalment>[];
    final base = valid ? amortise(principal, rate, months) : <Instalment>[];
    int total(List<Instalment> schedule) =>
        schedule.fold(0, (sum, row) => sum + row.interest);
    return Scaffold(
      appBar: AppBar(title: const Text('Loan & EMI planner')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Illustrative fixed-rate loan with monthly reducing balance. Excludes fees. No entries are posted.',
              ),
              for (final (i, label) in [
                'Principal (₹)',
                'Annual rate (0–100%)',
                'Term (1–480 months)',
                'Extra each month (₹, optional)',
              ].indexed)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextField(
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(labelText: label),
                    onChanged: (s) => setState(() => inputs[i] = s.trim()),
                  ),
                ),
              const SizedBox(height: 18),
              if (!valid)
                const Text(
                  'Enter a positive amount, annual percentage and whole months. Use up to two decimals for amounts and rate.',
                )
              else ...[
                DashboardBanner(
                  'EMI · ${workMoney(base.first.payment)}',
                  'With extra · ${workMoney(rows.first.payment)} / month\n${rows.length} payments · Interest ${workMoney(total(rows))}\nInterest saved · ${workMoney(total(base) - total(rows))}',
                ),
                ExpansionTile(
                  title: const Text('Repayment schedule'),
                  children: [
                    for (final (i, r) in rows.indexed)
                      ListTile(
                        title: Text('Month ${i + 1} · ${workMoney(r.payment)}'),
                        subtitle: Text(
                          'Interest ${workMoney(r.interest)} · Balance ${workMoney(r.remaining)}',
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
