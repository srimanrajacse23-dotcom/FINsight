import 'dart:async';

import 'package:finsight/auth/api_client.dart';
import 'package:finsight/auth/session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Storage implements Credentials {
  final token = Completer<String?>();
  @override
  Future<String?> read() => token.future;
  @override
  Future<void> save(String? value) async {}
}

void main() {
  test('Anonymous wake starts during credential read and refresh waits for readiness', () async {
    final storage = _Storage();
    final ready = Completer<http.Response>();
    final requests = <String>[];
    final api = ApiClient(
      'https://fixture.invalid',
      credentials: storage,
      waitForHost: true,
      client: MockClient((request) async {
        requests.add(request.url.path);
        if (request.url.path == '/ready') return ready.future;
        return http.Response('', 204);
      }),
    );
    final scope = ProviderContainer(
      overrides: [apiProvider.overrideWithValue(api)],
    );
    addTearDown(api.close);
    addTearDown(scope.dispose);
    final restored = scope.read(sessionProvider.future);
    await Future<void>.delayed(Duration.zero);
    expect(requests, ['/ready']);
    storage.token.complete('fixture');
    await Future<void>.delayed(Duration.zero);
    expect(requests, ['/ready']);
    ready.complete(http.Response('{"status":"ready"}', 200));
    expect(await restored, isNull);
    expect(requests, ['/ready', '/api/v1/auth/refresh']);
  });
}
