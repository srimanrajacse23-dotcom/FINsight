import '../app/android_tools.dart';

bool get canDownload => androidTools;
Future<void> downloadLedger(String content, bool demo) async {
  await saveFile(
    demo ? 'FINsight-demo.json' : 'FINsight-ledger.json',
    'application/json',
    content,
  );
}
