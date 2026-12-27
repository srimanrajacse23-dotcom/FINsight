import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/domain/planning.dart';
import '../../finance/domain/profile.dart';
import '../../finance/state/planner.dart';
import '../personal/plan/editor.dart';

class PolicyActions extends ConsumerWidget {
  const PolicyActions(this.policy, {super.key});
  final Policy policy;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = policy;
    final id = p.id!;
    final repo = ref.read(plannerProvider);
    final next = DateTime(p.expiry.year + 1, p.expiry.month, p.expiry.day);
    return Wrap(
      spacing: 6,
      children: [
        TextButton(
          onPressed: () => editRecord(
            context,
            'Renew ${p.provider}',
            (f) => [
              f.amount('Premium', p.premium),
              f.date('Renewal', next),
              f.date('Expiry', next),
              const Text(
                'Previously created bills keep their original amounts and dates.',
              ),
            ],
            (_, f) => repo.renew(
              id,
              f.dates['Renewal']!,
              f.dates['Expiry']!,
              f.money('Premium').minor,
            ),
            success: 'Policy renewed',
          ),
          child: const Text('Renew'),
        ),
        TextButton(
          onPressed: () => editRecord(
            context,
            'Schedule premium?',
            (_) => [
              Text(
                'Add one unpaid bill for ${localDate(p.renewal)}. Repeating this for the same renewal won’t add a duplicate.',
              ),
            ],
            (_, _) => repo.premium(id),
            success: 'Premium scheduled',
          ),
          child: const Text('Schedule premium'),
        ),
        TextButton(
          onPressed: () async {
            final key = 'claim${newId()}';
            await editRecord(
              context,
              'Track claim',
              (f) => [
                const Text(
                  'For record keeping only. No claim will be submitted.',
                ),
                f.text('Reference'),
                f.amount('Requested amount'),
              ],
              (_, f) async {
                await repo.record(
                  ProfileType.personal,
                  key,
                  'claim',
                  name: '${p.provider} · ${f["Reference"]}',
                  parent: id,
                  amount: f.money('Requested amount').minor,
                );
                if (context.mounted) {
                  ref.invalidate(bookProvider(ProfileType.personal));
                }
              },
              success: 'Claim added',
            );
          },
          child: const Text('Track claim'),
        ),
      ],
    );
  }
}
