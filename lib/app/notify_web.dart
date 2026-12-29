import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<bool> enableNotices() async {
  try {
    return (await web.Notification.requestPermission().toDart).toDart ==
        'granted';
  } catch (_) {
    return false;
  }
}

void sendNotice() {
  try {
    if (web.Notification.permission == 'granted') {
      web.Notification(
        'FINsight',
        web.NotificationOptions(
          body: 'You have a reminder. Open FINsight to review it.',
          tag: 'fin-review',
        ),
      );
    }
  } catch (_) {
    /* The in-app reminder remains available. */
  }
}
