import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/api_client.dart';
import '../data/remote_repository.dart';
import '../domain/ledger.dart';
import '../domain/money.dart';
import '../domain/transactions.dart';
import 'finance.dart';

final continuityProvider = Provider<Continuity?>((ref) {
  final repo = ref.watch(financeRepositoryProvider);
  if (repo is! RemoteRepository) return null;
  final state = Continuity(repo);
  ref.onDispose(state.dispose);
  unawaited(state.refresh());
  return state;
}, dependencies: [financeRepositoryProvider]);

// One queue per authenticated scope. Sync only drafts, never postings.
class Continuity extends ChangeNotifier {
  Continuity(this.repo);
  final RemoteRepository repo;
  bool? renew;
  bool busy = false, closed = false, failed = false;
  final pending = <String, Json>{};
  final saved = <String, Json>{};
  Timer? retry;
  void enqueue(String id, TransactionDraft draft) {
    pending[id] = {'id': id, ...repo.encodeDraft(draft)};
    notifyListeners();
    unawaited(refresh());
  }

  TransactionDraft? read(Json data) {
    final account = repo.localAccount(data['account']);
    if (account == null) return null;
    return TransactionDraft(
      type: TransactionType.values.byName(data['kind']),
      amount: MonetaryAmount(data['amount']),
      accountId: account,
      category: data['category'],
      description: data['description'],
      merchant: data['merchant'],
      date: DateTime.parse(data['date']).toLocal(),
    );
  }

  Future<void> refresh({bool? enable, String? remove}) async {
    if (closed || busy) return;
    busy = true;
    failed = false;
    retry?.cancel();
    try {
      if (enable != null) {
        await repo.api.call(
          'continuity/renew',
          method: 'POST',
          body: {'enabled': enable},
        );
      }
      if (remove != null && !closed) {
        await repo.api.call('continuity/drafts/$remove', method: 'DELETE');
        pending.remove(remove);
      }
      for (final id in pending.keys.toList()) {
        if (closed) return;
        await repo.api.call(
          'continuity/drafts',
          method: 'POST',
          body: pending[id],
        );
        pending.remove(id);
      }
      if (closed) return;
      final response = await repo.api.call('continuity');
      renew = response['renew'];
      saved
        ..clear()
        ..addEntries(
          (response['drafts'] as List).cast<Json>().map(
            (e) => MapEntry(e['id'] as String, e),
          ),
        );
    } catch (_) {
      failed = true;
    } finally {
      busy = false;
      if (!closed) {
        if (pending.isNotEmpty) {
          retry = Timer(const Duration(seconds: 30), refresh);
        }
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    closed = true;
    retry?.cancel();
    super.dispose();
  }
}
