import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import '../finance/domain/profile.dart';
import '../app/android_tools.dart';
import '../app/private_cache.dart';

const backendMode = bool.fromEnvironment('BACKEND');
final apiProvider = Provider<ApiClient>((ref) {
  final api = ApiClient.configured();
  ref.onDispose(api.close);
  return api;
});
final sessionProvider = AsyncNotifierProvider<Session, Json?>(
  Session.new,
  retry: (_, _) => null,
);

typedef SessionInfo = ({
  String? key,
  bool current,
  String start,
  String expiry,
  String? trusted,
});

class Session extends AsyncNotifier<Json?> {
  Future<Json?> launch(ApiClient api) async {
    final user = api.user;
    if (user == null ||
        !androidTools ||
        api.demoActive ||
        api.credentials == null) {
      return user;
    }
    try {
      final data = await PrivateCache(user['id'], 'identity').read();
      final start = ProfileType.tryParse(data?['profile'] ?? '');
      if (start != null) return {...user, 'launch': start.name};
    } on Exception {
      return user;
    }
    return user;
  }

  @override
  Future<Json?> build() async {
    final api = ref.watch(apiProvider);
    // Overlap the anonymous wake-up with secure storage. restore() joins
    // the same readiness future and still verifies credentials before use.
    if (api.waitForHost) {
      api.ensureReady().catchError((Object _) {});
    }
    final restored = await api.restore();
    api.expired = () {
      if (ref.mounted) state = const AsyncData(null);
    };
    return restored ? await launch(api) : null;
  }

  Future<void> login(
    String email,
    String password,
    String? name, {
    String? code,
  }) async {
    final api = ref.read(apiProvider);
    await api.login(email, password, name: name, code: code);
    final identity = await launch(api);
    if (ref.mounted) state = AsyncData(identity);
  }

  String? _notice;
  String? takeNotice() {
    final value = _notice;
    _notice = null;
    return value;
  }

  Future<void> switchDemo(bool enable, [Json? options]) async {
    final api = ref.read(apiProvider);
    final previous = api.demoActive ? (api.user?['id'] as String?) : null;
    await api.switchDemo(enable, options);
    if (previous != api.user?['id']) await PrivateCache.purge(previous);
    if (ref.mounted) {
      _notice = enable
          ? "${options?['months'] ?? 6} months of simulated activity are ready."
          : 'Demo cleared. Your original workspace is restored.';
      state = AsyncData(api.user);
    }
  }

  Future<void> changeEmail(Json details) async {
    await ref.read(apiProvider).changeEmail(details);
    if (ref.mounted) state = const AsyncData(null);
  }

  Future<void> rename(String name) async {
    if (name.isEmpty) throw StateError('Enter your name.');
    final api = ref.read(apiProvider);
    final user = await api.call('auth/me', method: 'PUT', body: {'name': name});
    if (ref.mounted) {
      api.renamed(user);
      state = AsyncData(api.user);
    }
  }

  Future<void> changePassword(String password, String replacement) async {
    await ref.read(apiProvider).changePassword(password, replacement);
    if (ref.mounted) state = const AsyncData(null);
  }

  Future<List<SessionInfo>> devices() async {
    final data = await ref.read(apiProvider).call('auth/sessions');
    String local(String value) =>
        DateTime.parse(value).toLocal().toString().substring(0, 16);
    return [
      for (final row in data['items'])
        (
          key: row['key'] as String?,
          current: row['current'] as bool,
          start: local(row['created']),
          expiry: local(row['expires']),
          trusted: row['trusted'] as String?,
        ),
    ];
  }

  Future<Json> exportLedger(bool demo) async {
    final api = ref.read(apiProvider);
    final id = api.user?['id'];
    final rows = await api.call('export/ledger');
    if (!ref.mounted ||
        id == null ||
        api.user?['id'] != id ||
        api.demoActive != demo) {
      throw StateError('Workspace changed');
    }
    return {
      'simulation': demo,
      'currency': 'INR',
      'unit': 'paise',
      'records': rows,
    };
  }

  Future<List<String>> signIns() async {
    final d = await ref.read(apiProvider).call('auth/sign-ins');
    return [
      for (final value in d['items'])
        DateTime.parse(value).toLocal().toString().substring(0, 16),
    ];
  }

  Future<void> endOthers() async {
    await ref
        .read(apiProvider)
        .call('auth/sessions/end-others', method: 'POST');
  }

  Future<void> erase(String password) async {
    final owner = ref.read(apiProvider).user?['id'] as String?;
    await ref.read(apiProvider).erase(password);
    await PrivateCache.purge(owner);
    if (owner != null) await PrivateCache(owner, 'device').save(null);
    if (ref.mounted) state = const AsyncData(null);
  }

  Future<void> logout() async {
    await ref.read(apiProvider).logout();
    if (ref.mounted) state = const AsyncData(null);
  }
}

typedef DemoCheck = ({Map<String, int> counts, String? code, String period});
final demoCheckProvider = FutureProvider.autoDispose<DemoCheck>((ref) async {
  final d = await ref.watch(apiProvider).call('demo/summary');
  String day(dynamic instant) => instant == null
      ? '—'
      : DateTime.parse(instant)
            .toUtc()
            .add(const Duration(hours: 5, minutes: 30))
            .toIso8601String()
            .substring(0, 10);
  return (
    counts: Map<String, int>.from(d['counts']),
    code: d['handle'] as String?,
    period: '${day(d["first"])} – ${day(d["last"])}',
  );
}, retry: (_, _) => null);
