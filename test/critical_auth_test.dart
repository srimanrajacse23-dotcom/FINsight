import 'package:finsight/auth/api_client.dart';
import 'package:finsight/app/private_cache.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  ApiClient setup(MockClientHandler handler) {
    final api = ApiClient(
      'https://fixture.invalid',
      client: MockClient(handler),
      waitForHost: true,
      retryDelay: Duration.zero,
    );
    addTearDown(api.close);
    return api;
  }

  test('Logout clears only the current Android workspace views and worksheet drafts', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final api = setup((r) async {
      if (r.method == 'GET') return http.Response('{"status":"ready"}', 200);
      if (r.url.path.endsWith('/login')) {
        return http.Response('{"access":"example","user":{"id":"a"}}', 200);
      }
      expect(r.url.path, '/api/v1/auth/logout');
      return http.Response('{}', 200);
    });
    await api.login('a@example.com', 'fictional-only');
    for (final key in [
      'pending.business',
      'overview.personal',
      'desk.merchant',
      'pending.freelancer',
    ]) {
      expect(await PrivateCache('a', key).save({'sample': 1}), isTrue);
    }
    await PrivateCache('b', 'pending.business').save({'sample': 2});
    await api.logout();
    for (final key in [
      'pending.business',
      'overview.personal',
      'desk.merchant',
      'pending.freelancer',
    ]) {
      expect(await PrivateCache('a', key).read(), isNull);
    }
    expect((await PrivateCache('b', 'pending.business').read())?['sample'], 2);
  });
  test(
    'Shared readiness recovers from gateway pages before one login',
    () async {
      final calls = <String>[];
      final api = setup((r) async {
        calls.add(r.url.path);
        if (r.method == 'GET') {
          expect(r.headers.containsKey('Authorization'), false);
          expect(r.body, isEmpty);
          if (calls.length == 1) return http.Response('gateway', 502);
          if (calls.length == 2) return http.Response('<html>', 200);
          return http.Response('{"status":"ready"}', 200);
        }
        return http.Response('{"access":"example","user":{"id":"a"}}', 200);
      });
      await Future.wait([
        api.ensureReady(),
        api.login('a@example.com', 'fictional-only'),
      ]);
      await api.ensureReady();
      expect(calls, ['/ready', '/ready', '/ready', '/api/v1/auth/login']);
      expect(api.accountId, 'a');
    },
  );
  test(
    'Unavailable host bounds retries and sends no registration data',
    () async {
      var count = 0;
      final api = setup((r) async {
        expect(r.method, 'GET');
        count++;
        return http.Response('', 503);
      });
      await expectLater(
        api.login('a@example.com', 'fictional-only', name: 'Demo'),
        throwsA(isA<ConnectionFailure>()),
      );
      expect(count, 20);
    },
  );
  test(
    'Lost response never replays password reset and clears readiness',
    () async {
      final calls = <String>[];
      final api = setup((r) async {
        calls.add(r.url.path);
        if (r.method == 'GET') return http.Response('{"status":"ready"}', 200);
        return http.Response('', 504);
      });
      await expectLater(
        api.recover('a@example.com', 'fixture', 'fictional-only'),
        throwsA(isA<ConnectionFailure>()),
      );
      await api.ensureReady();
      expect(calls, ['/ready', '/api/v1/auth/recover', '/ready']);
    },
  );
  test('No retry after a rate limit', () async {
    var calls = 0;
    final api = setup((r) async {
      calls++;
      return http.Response('', 429);
    });
    await expectLater(api.ensureReady(), throwsA(isA<ConnectionFailure>()));
    expect(calls, 1);
  });
}
