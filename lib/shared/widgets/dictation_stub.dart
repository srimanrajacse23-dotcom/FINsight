import 'package:flutter/services.dart';

import '../../app/android_tools.dart';

bool get canDictate => androidTools;
Future<String> listen() async =>
    await const MethodChannel('finsight/android')
        .invokeMethod<String>('listen') ??
    '';
