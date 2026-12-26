import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../shared/widgets/finsight_section_card.dart';
import '../data/personal_dashboard_data.dart';
import 'purchase.dart';

class WhatIfScreen extends StatefulWidget {
  const WhatIfScreen({super.key});

  @override
  State<WhatIfScreen> createState() => _WhatIfScreenState();
}

class _WhatIfScreenState extends State<WhatIfScreen> {
  final data = PersonalDashboardData.demo();
  String amount = '';

  @override
  Widget build(BuildContext context) {
    final cost = parsePaise(amount);
    final result = cost == null ? null : PurchaseImpact(data, cost);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('What if I buy it?', style: AppTypography.headline),
              const SizedBox(height: 8),
              const Text(
                PersonalDashboardData.simulatedNote,
                style: AppTypography.caption,
              ),
              const SizedBox(height: 20),
              FinsightSectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (value) => setState(() => amount = value),
                      decoration: InputDecoration(
                        labelText: 'Purchase amount',
                        prefixText: '₹ ',
                        hintText: '2500.00',
                        errorMaxLines: 3,
                        errorText: amount.isNotEmpty && cost == null
                            ? 'Enter a positive amount with up to 10 digits and 2 decimal places, without commas.'
                            : null,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Preview a one-time expense this month. Your records stay unchanged.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FinsightSectionCard(
                color: AppColors.mint,
                title: result == null ? 'Before purchase' : 'After purchase',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (result != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          result.assessment,
                          style: AppTypography.subtitle,
                        ),
                      ),
                    _metric(
                      'Available balance',
                      data.totalBalance,
                      result?.balance,
                    ),
                    _metric(
                      'Monthly budget left',
                      data.budget.remaining,
                      result?.budget,
                    ),
                    _metric(
                      'Safe to spend',
                      data.safeToSpend,
                      result?.allowance,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metric(String label, double initial, int? remaining) {
    final shortfall = remaining != null && remaining < 0;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        children: [
          Text(label),
          Text(
            shortfall
                ? '${formatRupees(-remaining / 100)} short'
                : formatRupees(remaining == null ? initial : remaining / 100),
            style: AppTypography.subtitle,
          ),
        ],
      ),
    );
  }
}
