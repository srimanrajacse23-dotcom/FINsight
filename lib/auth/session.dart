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

  Future<void> erase(String password) async {
    await ref.read(apiProvider).erase(password);
    if (ref.mounted) state = const AsyncData(null);
  }

  Future<void> logout() async {
    await ref.read(apiProvider).logout();
    if (ref.mounted) state = const AsyncData(null);
  }
}
