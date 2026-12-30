import 'android_tools.dart';

Future<bool> enableNotices() => deviceAction('enable');
void sendNotice() {
  deviceAction('notify');
}
