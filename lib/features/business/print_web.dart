import 'package:web/web.dart' as web;

const canPrint = true;

/// Use text nodes for all private data and keep the sheet off the network.
void printSheet(String title, List<String> lines) {
  final frame = web.HTMLIFrameElement()
    ..style.cssText =
        'position:fixed;left:-10000px;width:800px;height:1100px;border:0';
  web.document.body!.append(frame);
  try {
    final doc = frame.contentDocument!..title = title;
    final body = doc.body!
      ..style.cssText =
          'font:16px sans-serif;color:#14352b;margin:48px;overflow-wrap:anywhere';
    void line(String text, String style) {
      final row = web.HTMLDivElement()
        ..textContent = text
        ..style.cssText = style;
      body.append(row);
    }

    line('FINsight', 'font-size:28px;font-weight:bold;color:#075d43');
    line(
      title,
      'font-size:24px;margin:16px 0 36px;padding-bottom:16px;border-bottom:3px solid #075d43',
    );
    for (final text in lines) {
      line(
        text,
        'padding:12px 0;border-bottom:1px solid #dae6df;${text.startsWith("Balance   ") ? "font-weight:bold;font-size:20px" : ""}',
      );
    }
    frame.contentWindow!.print();
  } finally {
    frame.remove();
  }
}
