import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../shared/widgets/finsight_section_card.dart';
import '../../finance/domain/ledger.dart';
import '../../finance/data/remote_repository.dart';
import '../../finance/domain/money.dart';
import 'plan/editor.dart';

class AddAccount extends StatelessWidget {
  const AddAccount({super.key});
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    icon: const Icon(Icons.add),
    label: const Text('Create account'),
    onPressed: () => editRecord(
      context,
      'New financial account',
      (f) => [
        f.text('Account name'),
        f.choice('Account type', ['bank', 'cash']),
        f.amount('Opening balance (optional)', null, true),
      ],
      (r, f) async {
        const label = 'Opening balance (optional)';
        await (r as RemoteRepository).addAccount(
          f['Account name'],
          f['Account type'],
          f[label].isEmpty ? MonetaryAmount(0) : f.money(label),
        );
      },
    ),
  );
}

/// The server snapshot owns progress. Only the disclosure state is local.
class FirstSteps extends StatefulWidget {
  const FirstSteps(this.data, {super.key});
  final FinancialSnapshot data;
  @override
  State<FirstSteps> createState() => _FirstStepsState();
}

class _FirstStepsState extends State<FirstSteps> {
  bool skipped = false;
  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final posted = data.recentTransactions.isNotEmpty;
    if (data.accounts.isEmpty ||
        data.recentTransactions.length > 1 ||
        (posted && data.period.active)) {
      return const SizedBox.shrink();
    }
    if (skipped) {
      return TextButton(
        onPressed: () => setState(() => skipped = false),
        child: const Text('Resume setup'),
      );
    }
    Widget step(bool done, String label, VoidCallback action) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        done ? Icons.check_circle_outline : Icons.radio_button_unchecked,
      ),
      title: Text(label),
      subtitle: done ? const Text('Complete') : null,
      trailing: done ? null : const Icon(Icons.chevron_right),
      onTap: done ? null : action,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: FinsightSectionCard(
        title: 'Your first steps',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Account created · Opening balance recorded'),
            step(
              posted,
              'Record your first transaction',
              () => context.go(
                AppRoutes.profileTab('personal', AppRoutes.tabTrack),
              ),
            ),
            step(
              data.period.active,
              'Set a monthly budget (optional)',
              () => context.go(AppRoutes.plan(PlanSection.budgets)),
            ),
            TextButton(
              onPressed: () => setState(() => skipped = true),
              child: const Text('Skip for now'),
            ),
          ],
        ),
      ),
    );
  }
}
