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
  Future<void> draft(String kind, List<Object> values, int version) async {
    check();
    final random = Random.secure();
    final key = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    if (await pending.read() != null) {
      throw StateError('Review your existing draft first.');
    }
    check();
    if (!await pending.save({
      'kind': kind,
      'values': values,
      'version': version,
      'key': key,
    })) {
      throw StateError('Device storage unavailable');
    }
  }

  void check() {
    if (owner != api.user?['id']) throw StateError('Workspace changed');
  }

  Future<Json> read() async {
    check();
    final draft = androidTools ? await pending.read() : null;
    check();
    try {
      final data = await api.call(path);
      check();
      await cache.save(data);
      if (draft != null &&
          (data['rows'] as List).any((r) => r['draft'] == draft['key'])) {
        check();
        await pending.save(null);
        return data;
      }
      return {...data, 'draft': ?draft};
    } on ConnectionFailure {
      check();
      final data = await cache.read();
      if (data == null) rethrow;
      check();
      return {...data, 'offline': true, 'draft': ?draft};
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
      await pending.save(null);
    }
    await cache.save(null);
  }
}
