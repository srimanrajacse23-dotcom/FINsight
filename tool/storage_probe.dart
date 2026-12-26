import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:finsight/auth/api_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final token = Random.secure().nextInt(1 << 30).toString();
  final vault = NativeCredentials('finsight.qa.$token');
  try {
    await vault.save(token);
    if (await vault.read() != token) throw StateError('Read failed');
  } finally {
    await vault.save(null);
  }
  if (await vault.read() != null) throw StateError('Removal failed');
  debugPrint('FINsight native storage probe passed');
  runApp(const SizedBox.shrink());
}
