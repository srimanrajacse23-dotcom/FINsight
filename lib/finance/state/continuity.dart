import 'dart:async';

import '../../app/private_cache.dart';
import '../../app/android_tools.dart';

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
  unawaited(state.restore());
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
  late final cache = PrivateCache(repo.profile.id, 'drafts');
  bool persisted = false;
  Future<void> restore() async {
    if (androidTools) {
      try {
        final data = await cache.read();
        if (closed) return;
        if (data != null) pending.addAll(data.cast<String, Json>());
        persisted = true;
      } on Exception {
        if (!closed) {
          failed = true;
          notifyListeners();
        }
      }
    }
    await refresh();
  }

  Future<bool> enqueue(String id, TransactionDraft draft) async {
    pending[id] = {'id': id, ...repo.encodeDraft(draft)};
    final durable = await cache.save(pending);
    persisted = durable;
    if (!closed) {
      notifyListeners();
      unawaited(refresh());
    }
    return durable;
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
        if (!closed) await cache.save(pending.isEmpty ? null : pending);
      }
      for (final id in pending.keys.toList()) {
        if (closed) return;
        await repo.api.call(
          'continuity/drafts',
          method: 'POST',
          body: pending[id],
        );
        pending.remove(id);
        if (!closed) await cache.save(pending.isEmpty ? null : pending);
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
