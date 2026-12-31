import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/state/continuity.dart';
import '../../finance/domain/ledger.dart';
import '../../finance/domain/money.dart';
import 'transaction_dialog.dart';

class DraftShelf extends ConsumerWidget {
  const DraftShelf(this.snapshot, {super.key});
  final FinancialSnapshot snapshot;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(continuityProvider);
    if (state == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final rows = {...state.saved, ...state.pending};
        return ExpansionTile(
          key: PageStorageKey(state),
          title: Text('Drafts · ${rows.length}'),
          subtitle: Text(
            state.failed
                ? 'Could not sync · Retry'
                : 'Only reviewed entries affect balances',
          ),
          children: [
            if (state.pending.isNotEmpty)
              Text(
                state.persisted
                    ? 'Saved on this device · Waiting to sync'
                    : 'Waiting to sync. Keep this session open.',
              ),
            if (state.conflicts.isNotEmpty)
              const Text(
                'Some drafts need review. Other drafts sync separately. Retry after correcting the account or discard only the local copy.',
              ),
            for (final entry in rows.entries)
              ListTile(
                title: Text(entry.value['description']),
                subtitle: Text(
                  '${state.conflicts.containsKey(entry.key) ? "${state.conflicts[entry.key]} · " : ""}${formatRupees(MonetaryAmount(entry.value["amount"]))} · ${state.pending.containsKey(entry.key) ? "Waiting" : "Synced"}',
                ),
                onTap: state.busy || state.pending.containsKey(entry.key)
                    ? null
                    : () async {
                        final draft = state.read(entry.value);
                        if (draft == null ||
                            !snapshot.balances.containsKey(draft.accountId)) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Original account unavailable. Refresh accounts.',
                              ),
                            ),
                          );
                          return;
                        }
                        if (await openTransaction(
                          context,
                          snapshot,
                          draft.type,
                          draft: draft,
                          draftId: entry.key,
                        )) {
                          await state.refresh();
                        }
                      },
                trailing: IconButton(
                  tooltip: 'Delete draft',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: state.busy
                      ? null
                      : () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: Text(
                                state.pending.containsKey(entry.key)
                                    ? 'Discard only this local draft?'
                                    : 'Delete synced draft?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(c),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(c, true),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await state.refresh(remove: entry.key);
                          }
                        },
                ),
              ),
            TextButton(
              onPressed: state.busy ? null : state.refresh,
              child: const Text('Sync drafts'),
            ),
          ],
        );
      },
    );
  }
}

class RenewBudget extends ConsumerWidget {
  const RenewBudget({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(continuityProvider);
    if (state == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: state,
      builder: (_, _) => Column(
        children: [
          SwitchListTile(
            title: const Text('Repeat monthly budget'),
            subtitle: const Text(
              'Copy the latest active limits and categories at sign-in or session refresh. No spending or unused funds carry over.',
            ),
            value: state.renew ?? false,
            onChanged: state.busy || state.renew == null
                ? null
                : (v) => state.refresh(enable: v),
          ),
          if (state.failed)
            TextButton(
              onPressed: state.refresh,
              child: const Text('Sync failed · Reload preferences'),
            ),
        ],
      ),
    );
  }
}
