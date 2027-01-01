import '../app/private_cache.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

abstract interface class Credentials {
  Future<String?> read();
  Future<void> save(String? value);
}

class NativeCredentials implements Credentials {
  NativeCredentials(this.key);
  final String key;
  final storage = const FlutterSecureStorage();
  @override
  Future<String?> read() => storage.read(key: key);
  @override
  Future<void> save(String? value) => value == null
      ? storage.delete(key: key)
      : storage.write(key: key, value: value);
}

class DraftConflict extends StateError {
  DraftConflict(super.message);
}

class ConnectionFailure extends StateError {
  ConnectionFailure(super.message);
}

class ApiClient {
  ApiClient(
    this.base, {
    http.Client? client,
    this.credentials,
    this.waitForHost = false,
    this.retryDelay = const Duration(seconds: 4),
  }) : _client = client ?? http.Client();
  factory ApiClient.configured() {
    const url = String.fromEnvironment('API_URL');
    final base = url.isEmpty && kIsWeb ? Uri.base.origin : url;
    if (!base.startsWith('https://') &&
        !RegExp(r'^http://(127\.0\.0\.1|localhost|10\.0\.2\.2)(:\d+)?$')
            .hasMatch(base)) {
      throw StateError(
        'Configure API_URL using HTTPS or a local development host.',
      );
    }
    return ApiClient(
      base,
      waitForHost: const bool.fromEnvironment('LIVE_DEMO'),
      credentials: kIsWeb ? null : NativeCredentials('finsight.refresh.$base'),
    );
  }
  final String base;
  final http.Client _client;
  final Credentials? credentials;
  String? _access;
  Json? user;
  Json? _administrator;
  String? get accountId => (_administrator ?? user)?['id'] as String?;
  bool get demoActive => user?['simulation'] == true;
  void _selectUser(Json identity, Json? demo) {
    _administrator = demo == null ? null : identity;
    final generation = demo?['generation'];
    user = generation != null
        ? {
            'id': generation,
            'name': demo?['guest'] ?? 'Ananya',
            if (demo?['guest'] != null) 'guest': true,
            'email': 'simulation@demo.invalid',
            'demoAdmin': true,
            'simulation': true,
          }
        : {...identity, if (demo != null) 'demoAdmin': true};
  }

  Future<void> switchDemo(bool enable, [Json? options]) async {
    final identity = _administrator;
    if (identity == null ||
        (enable == demoActive && options?["reset"] != true)) {
      throw StateError('Check demo access and reload.');
    }
    final result = await call(
      options?['code'] != null
          ? 'demo/join'
          : enable
          ? 'demo/start'
          : 'demo/clear',
      body: options,
      method: 'POST',
    );
    if (enable != (result['generation'] != null)) {
      throw StateError('Reload to verify the workspace.');
    }
    _selectUser(identity, result);
  }

  void renamed(Json identity) =>
      _selectUser(identity, _administrator == null ? null : {});

  VoidCallback? expired;
  Future<bool>? _refresh;

  final bool waitForHost;
  final Duration retryDelay;
  Future<void>? _warming;
  bool _closed = false;
  final Stopwatch _readyAge = Stopwatch();

  // Only retry anonymous readiness reads. Never replay a submitted form.
  Future<void> ensureReady() {
    if (!waitForHost ||
        (_readyAge.isRunning &&
            _readyAge.elapsed < const Duration(seconds: 30))) {
      return Future.value();
    }
    return _warming ??= _probe().whenComplete(() => _warming = null);
  }

  Future<void> _probe() async {
    final elapsed = Stopwatch()..start();
    for (var attempt = 0; attempt < 20 && !_closed; attempt++) {
      if (attempt > 0) await Future<void>.delayed(retryDelay);
      if (_closed || elapsed.elapsed >= const Duration(seconds: 84)) break;
      try {
        final response = await _client
            .get(Uri.parse('$base/ready'))
            .timeout(const Duration(seconds: 8));
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data is Map && data['status'] == 'ready') {
            _readyAge.reset();
            _readyAge.start();
            return;
          }
        } else if (![502, 503, 504].contains(response.statusCode)) {
          break;
        }
      } on Exception {
        // A sleeping instance may time out or return a gateway page.
      }
    }
    throw ConnectionFailure(
      'FINsight is unavailable. Your request was not sent. Check your connection and try again.',
    );
  }

  Future<http.Response> _send(String method, String path, Object? body) async {
    final req = http.Request(method, Uri.parse('$base/api/v1/$path'))
      ..headers.addAll({
        'Content-Type': 'application/json',
        if (credentials != null) 'X-Client': 'native',
        if (demoActive) 'X-Finsight-Demo': user!['id'] as String,
        if (_access != null) 'Authorization': 'Bearer $_access',
      });
    if (body != null) req.bodyBytes = utf8.encode(jsonEncode(body));
    try {
      return await _client
          .send(req)
          .then(http.Response.fromStream)
          .timeout(
            Duration(
              seconds: switch (path) {
                'demo/start' ||
                'demo/join' ||
                'auth/recover' ||
                'auth/register' ||
                'auth/login' ||
                'auth/refresh' => 90,
                _ => 20,
              },
            ),
          );
    } on Exception {
      throw ConnectionFailure(
        'Cannot reach FINsight. Check the connection and reload before retrying a save.',
      );
    }
  }

  Json _decode(http.Response response) {
    if (response.statusCode == 502 ||
        response.statusCode == 503 ||
        response.statusCode == 504) {
      _readyAge.stop();
      throw ConnectionFailure(
        'FINsight is waking up or unavailable. Wait a minute and try again.',
      );
    }
    if (response.statusCode == 429) {
      throw StateError('Too many attempts. Try again in one minute.');
    }
    if (response.statusCode == 401) {
      throw StateError('Incorrect credentials or expired session.');
    }
    if (response.statusCode >= 400) {
      if (response.statusCode == 409) {
        throw StateError(
          (jsonDecode(response.body)['detail'] as String?) ?? 'Record conflict',
        );
      }
      throw StateError(
        response.statusCode == 422
            ? 'Check the supplied fields.'
            : 'Request failed (${response.statusCode}).',
      );
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Json;
  }

  Future<void> _accept(Json result) async {
    await credentials?.save(result['refresh']);
    _access = result['access'];
    _selectUser(result['user'] as Json, result['demo'] as Json?);
  }

  Future<void> login(
    String email,
    String password, {
    String? name,
    String? code,
  }) async {
    await ensureReady();
    final body = {'email': email.trim(), 'password': password};
    if (name != null) {
      final created = await _send('POST', 'auth/register', {
        ...body,
        'name': name.trim(),
      });
      if (created.statusCode == 409) {
        throw StateError('This email is already registered. Log in instead.');
      }
      if (created.statusCode == 422) {
        throw StateError(
          'Check your email address, display name and password.',
        );
      }
      _decode(created);
    }
    if (code != null && code.isNotEmpty) body['code'] = code;
    await _accept(_decode(await _send('POST', 'auth/login', body)));
  }

  Future<void> recover(String email, String code, String password) async {
    await ensureReady();
    _decode(
      await _send('POST', 'auth/recover', {
        'email': email,
        'code': code,
        'new_password': password,
      }),
    );
    await _clear();
  }

  Future<void> _clear() async {
    _access = null;
    user = null;
    _administrator = null;
    await credentials?.save(null);
  }

  Future<bool> restore() =>
      _refresh ??= _rotate().whenComplete(() => _refresh = null);
  Future<bool> _rotate() async {
    final token = await credentials?.read();
    if (credentials != null && token == null) return false;
    await ensureReady();
    if (_closed ||
        (credentials != null && token != await credentials!.read())) {
      return false;
    }
    final response = await _send('POST', 'auth/refresh', {'refresh': ?token});
    if (response.statusCode == 401 || response.statusCode == 204) {
      await _clear();
      expired?.call();
      return false;
    }
    final result = _decode(response);
    if (user != null &&
        user!['id'] !=
            (result['demo']?['generation'] ?? result['user']['id'])) {
      await _clear();
      expired?.call();
      return false;
    }
    await _accept(result);
    return true;
  }

  Stream<Json> conversation(Json body, Future<void> cancel) async* {
    final owner = user?['id'];
    if (owner == null || _access == null) throw StateError('Sign in first.');
    for (var attempt = 0; attempt < 2; attempt++) {
      final token = _access;
      final request =
          http.AbortableRequest(
              'POST',
              Uri.parse('$base/api/v1/coach/chat'),
              abortTrigger: cancel,
            )
            ..headers.addAll({
              'Content-Type': 'application/json',
              if (credentials != null) 'X-Client': 'native',
              if (demoActive) 'X-Finsight-Demo': owner as String,
              'Authorization': 'Bearer $token',
            })
            ..bodyBytes = utf8.encode(jsonEncode(body));
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (owner != user?['id'] || _access == null) {
        throw StateError('Session changed');
      }
      if (response.statusCode != 200) {
        final failure = await http.Response.fromStream(response);
        if (response.statusCode == 401 && attempt == 0) {
          if (token == _access && !await restore()) {
            throw StateError('Session expired');
          }
          if (owner != user?['id'] || _access == null) {
            throw StateError('Session changed');
          }
          continue;
        }
        if (response.statusCode == 409 &&
            failure.body.contains('Workspace changed. Reload FINsight.')) {
          if (demoActive) await PrivateCache.purge(owner as String?);
          await _clear();
          expired?.call();
        }
        throw StateError('Coach unavailable');
      }
      await for (final line
          in response.stream
              .timeout(const Duration(seconds: 30))
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        if (owner != user?['id'] || _access == null) {
          throw StateError('Session changed');
        }
        if (line.isNotEmpty) yield jsonDecode(line) as Json;
      }
      return;
    }
  }

  Future<Json> call(
    String path, {
    String method = 'GET',
    Json? body,
    List<Json>? bodyList,
  }) async {
    final response = await _authorized(path, method, bodyList ?? body);
    if (path == 'continuity/drafts' &&
        method == 'POST' &&
        [404, 409, 422].contains(response.statusCode)) {
      final detail = response.statusCode == 409
          ? jsonDecode(response.body)['detail']
          : null;
      throw DraftConflict(
        detail is String ? detail : 'Check the account and draft details.',
      );
    }
    return _decode(response);
  }

  Future<Uint8List> attachment(String key) async {
    final response = await _authorized('insurance/$key/document', 'GET', null);
    if (response.statusCode != 200) {
      throw StateError('Cannot load attachment');
    }
    return response.bodyBytes;
  }

  Future<http.Response> _authorized(
    String path,
    String method,
    Object? body,
  ) async {
    final owner = user?['id'];
    final before = _access;
    if (before == null) throw StateError('Sign in first.');
    var response = await _send(method, path, body);
    if (response.statusCode == 401) {
      if (before == _access && !await restore()) {
        throw StateError('Session expired.');
      }
      if (_access == null || owner != user?['id']) {
        throw StateError('Session expired.');
      }
      response = await _send(method, path, body);
    }
    if (owner != user?['id']) {
      throw StateError('Session changed');
    }
    if (response.statusCode == 409 &&
        response.body.contains('Workspace changed. Reload FINsight.')) {
      if (demoActive) await PrivateCache.purge(owner as String?);
      await _clear();
      expired?.call();
      throw StateError('Simulation changed. Sign in again.');
    }
    return response;
  }

  Future<void> changePassword(String password, String replacement) async {
    await call(
      'auth/change-password',
      method: 'POST',
      body: {'password': password, 'new_password': replacement},
    );
    await _clear();
  }

  Future<void> changeEmail(Json details) async {
    await call('auth/change-email', method: 'POST', body: details);
    await _clear();
  }

  Future<void> erase(String password) async {
    await call(
      'auth/erase',
      method: 'POST',
      body: {'password': password, 'confirmation': 'DELETE'},
    );
    await _clear();
  }

  Future<void> logout() async {
    final workspace = user?['id'] as String?;
    await call('auth/logout', method: 'POST');
    await _clear();
    if (workspace != null) await PrivateCache.clearWorkspaceViews(workspace);
  }

  void close() {
    _closed = true;
    _client.close();
  }
}
