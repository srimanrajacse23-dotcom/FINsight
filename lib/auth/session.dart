import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';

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

typedef SessionInfo = ({bool current, String start, String expiry});

class Session extends AsyncNotifier<Json?> {
  @override
  Future<Json?> build() async {
    final api = ref.watch(apiProvider);
    final restored = await api.restore();
    api.expired = () {
      if (ref.mounted) state = const AsyncData(null);
    };
    return restored ? api.user : null;
  }

  Future<void> login(String email, String password, String? name) async {
    final api = ref.read(apiProvider);
    await api.login(email, password, name: name);
    if (ref.mounted) state = AsyncData(api.user);
  }

  String? _notice;
  String? takeNotice() {
    final value = _notice;
    _notice = null;
    return value;
  }

  Future<void> switchDemo(bool enable) async {
    final api = ref.read(apiProvider);
    await api.switchDemo(enable);
    if (ref.mounted) {
      _notice = enable
          ? 'Six months of simulated activity are ready.'
          : 'Demo cleared. Your original workspace is restored.';
      state = AsyncData(api.user);
    }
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
          current: row['current'] as bool,
          start: local(row['created']),
          expiry: local(row['expires']),
        ),
    ];
  }

  Future<void> endOthers() async {
    await ref
        .read(apiProvider)
        .call('auth/sessions/end-others', method: 'POST');
  }

  Future<void> erase(String password) async {
    await ref.read(apiProvider).erase(password);
    if (ref.mounted) state = const AsyncData(null);
  }

  Future<void> logout() async {
    await ref.read(apiProvider).logout();
    if (ref.mounted) state = const AsyncData(null);
  }
}
