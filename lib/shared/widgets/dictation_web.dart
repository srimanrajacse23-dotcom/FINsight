import 'dart:js_interop';

@JS('finCanDictate')
external JSBoolean? get _available;
bool get canDictate => _available?.toDart ?? false;

@JS('finDictate')
external JSPromise<JSString> _dictate();
Future<String> listen() async => (await _dictate().toDart).toDart;
