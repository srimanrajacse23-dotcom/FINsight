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
  final conflicts = <String, String>{};
  bool get current => !closed && repo.profile.id == repo.api.user?['id'];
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
        if (data != null) {
          for (final entry in data.entries) {
            pending.putIfAbsent(entry.key, () => entry.value as Json);
          }
        }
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
    if (!current || pending.containsKey(id)) {
      throw StateError('Reopen drafts to review this entry.');
    }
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
    if (!current || busy) return;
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
      if (remove != null && current) {
        if (!pending.containsKey(remove)) {
          await repo.api.call('continuity/drafts/$remove', method: 'DELETE');
        }
        if (!current) return;
        conflicts.remove(remove);
        pending.remove(remove);
        if (!closed) await cache.save(pending.isEmpty ? null : pending);
      }
      for (final id in pending.keys.toList()) {
        if (!current) return;
        try {
          await repo.api.call(
            'continuity/drafts',
            method: 'POST',
            body: pending[id],
          );
        } on DraftConflict catch (e) {
          conflicts[id] = e.message;
          continue;
        }
        if (!current) return;
        conflicts.remove(id);
        pending.remove(id);
        if (!closed) await cache.save(pending.isEmpty ? null : pending);
      }
      if (!current) return;
      final response = await repo.api.call('continuity');
      if (!current) return;
      failed = conflicts.isNotEmpty;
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
        if (current && pending.keys.any((id) => !conflicts.containsKey(id))) {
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
