import 'dart:math';

import '../../auth/api_client.dart';
import '../../app/android_tools.dart';
import '../../app/private_cache.dart';
import '../domain/profile.dart';

class DeskRepository {
  DeskRepository(this.api, this.profile) : owner = api.user!['id'] as String;
  final ApiClient api;
  final ProfileType profile;
  final String owner;
  String get path => 'desk/${profile.name}';
  PrivateCache get cache => PrivateCache(owner, 'desk.${profile.name}');
  PrivateCache get pending => PrivateCache(owner, 'pending.${profile.name}');
  Future<List<Json>> queue() async {
    check();
    final local = await pending.read();
    check();
    if (local == null) return [];
    return local['queue'] == null ? [local] : List<Json>.from(local['queue']);
  }

  Future<void> store(List<Json> rows) async {
    check();
    if (!await pending.save(rows.isEmpty ? null : {'queue': rows})) {
      throw StateError('Device storage unavailable');
    }
  }

  Future<void> discard(String key) async {
    final rows = await queue();
    rows.removeWhere((row) => row['key'] == key);
    await store(rows);
  }

  Future<void> draft(String kind, List<Object> values, int version) async {
    check();
    final random = Random.secure();
    final key = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final rows = await queue();
    if (values.isEmpty || rows.length >= 20) {
      throw StateError('Review existing drafts first.');
    }
    rows.add({'kind': kind, 'values': values, 'version': version, 'key': key});
    await store(rows);
  }

  void check() {
    if (owner != api.user?['id']) throw StateError('Workspace changed');
  }

  Future<Json> read() async {
    check();
    final drafts = androidTools ? await queue() : <Json>[];
    Json merge(Json data) => {
      ...data,
      'draft': ?drafts.firstOrNull,
      'queued': drafts.length,
    };
    check();
    try {
      final data = await api.call(path);
      check();
      await cache.save(data);
      if (drafts.isNotEmpty) {
        final before = drafts.length;
        final accepted = (data['rows'] as List).map((r) => r['draft']).toSet();
        drafts.removeWhere((d) => accepted.contains(d['key']));
        if (before != drafts.length) await store(drafts);
      }
      return merge(data);
    } on ConnectionFailure {
      check();
      final data = await cache.read();
      if (data == null) rethrow;
      check();
      return merge({...data, 'offline': true});
    }
  }

  Future<void> save(
    int version,
    String kind,
    String action, {
    String? key,
    List<Object>? values,
    Json? link,
  }) async {
    check();
    await api.call(
      path,
      method: 'POST',
      body: {
        ...?link,
        'version': version,
        'kind': kind,
        'action': action,
        'key': ?key,
        'values': ?values,
      },
    );
    if (action == 'add' && key != null) {
      check();
      await discard(key);
    }
    await cache.save(null);
  }
}
