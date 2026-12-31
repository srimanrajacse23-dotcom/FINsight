import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool get androidTools =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
const _channel = MethodChannel('finsight/android');
Future<bool> saveFile(String name, String mime, String content) async =>
    await _channel.invokeMethod<bool>('save', {
      'name': name,
      'mime': mime,
      'content': content,
    }) ??
    false;

Future<bool> deviceAction(String action, [Map<String, dynamic>? args]) async {
  if (!androidTools) return false;
  try {
    return await _channel.invokeMethod<bool>(action, args) ?? true;
  } on Exception {
    return false;
  }
}

void printDocument(String title, List<String> lines) {
  deviceAction('print', {
    'content': [title, 'Simulated financial activity', '', ...lines].join('\n'),
  });
}

Future<int?> goldTarget() async {
  try {
    return await _channel.invokeMethod<int>('goldTarget');
  } on Exception {
    return null;
  }
}

Future<String> downloadUpdate(
  String version,
  int build,
  String hash, {
  bool automatic = false,
}) async {
  if (!androidTools) return 'unsupported';
  try {
    return await _channel.invokeMethod<String>('downloadUpdate', {
          'version': version,
          'build': build,
          'hash': hash,
          'automatic': automatic,
        }) ??
        'failed';
  } on Exception {
    return 'failed';
  }
}
