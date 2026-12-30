import 'dart:js_interop';

import 'package:web/web.dart' as web;

const canDownload = true;
Future<void> downloadLedger(String content, bool demo) async {
  final url = web.URL.createObjectURL(
    web.Blob(
      [content.toJS].toJS,
      web.BlobPropertyBag(type: 'application/json'),
    ),
  );
  try {
    (web.HTMLAnchorElement()
          ..href = url
          ..download = demo ? 'FINsight-demo.json' : 'FINsight-ledger.json')
        .click();
  } finally {
    Future<void>.delayed(
      const Duration(seconds: 10),
      () => web.URL.revokeObjectURL(url),
    );
  }
}
