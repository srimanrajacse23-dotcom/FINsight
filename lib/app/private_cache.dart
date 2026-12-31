import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'android_tools.dart';

// Serialize operations so an older save cannot overtake a newer edit or purge.
class PrivateCache {
  PrivateCache(this.owner, this.section);
  final String owner, section;
  String get key =>
      'finsight.v1.${const String.fromEnvironment('API_URL')}.$owner.$section';
  static const storage = FlutterSecureStorage();
  static Future<void>? _tail;
  Future<Map<String, dynamic>?> read() async {
    if (!androidTools) return null;
    await _tail;
    final raw = await storage.read(key: key);
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<bool> save(Map<String, dynamic>? data) async {
    if (!androidTools) return false;
    final value = data == null ? null : jsonEncode(data);
    bool ok = true;
    final write = _tail = (_tail ?? Future<void>.value())
        .then(
          (_) => value == null
              ? storage.delete(key: key)
              : storage.write(key: key, value: value),
        )
        .catchError((Object _) {
          ok = false;
        });
    await write;
    if (identical(write, _tail)) _tail = null;
    return ok;
  }

  static Future<void> clearWorkspaceViews(String owner) async {
    if (!androidTools) return;
    for (final profile in ['personal', 'business', 'merchant', 'freelancer']) {
      for (final section in ['pending', 'overview', 'desk']) {
        await PrivateCache(owner, '$section.$profile').save(null);
      }
    }
  }

  static Future<void> purge(String? owner) async {
    if (owner == null) return;
    await clearWorkspaceViews(owner);
    for (final s in [
      'preferences',
      'identity',
      for (final profile in ['personal', 'business', 'merchant', 'freelancer'])
        'coach.$profile',
      'drafts',
    ]) {
      await PrivateCache(owner, s).save(null);
    }
  }
}
