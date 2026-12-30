import '../../app/android_tools.dart';

bool get canPrint => androidTools;
void printSheet(String title, List<String> lines) =>
    printDocument(title, lines);
