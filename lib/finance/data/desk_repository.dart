import '../../auth/api_client.dart';
import '../../app/private_cache.dart';
import '../domain/profile.dart';

class DeskRepository {
  DeskRepository(this.api, this.profile) : owner = api.user!['id'] as String;
  final ApiClient api;
  final ProfileType profile;
  final String owner;
  String get path => 'desk/${profile.name}';
  PrivateCache get cache => PrivateCache(owner, 'desk.${profile.name}');
  void check() {
    if (owner != api.user?['id']) throw StateError('Workspace changed');
  }

  Future<Json> read() async {
    check();
    try {
      final data = await api.call(path);
      check();
      await cache.save(data);
      return data;
    } on ConnectionFailure {
      check();
      final data = await cache.read();
      if (data == null) rethrow;
      return {...data, 'offline': true};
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
    await cache.save(null);
  }
}
