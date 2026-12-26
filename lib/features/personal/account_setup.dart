import 'package:flutter/material.dart';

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
